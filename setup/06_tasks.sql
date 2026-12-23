-- =============================================================================
-- 06 · Production task graph                              (Workshop Module 5)
-- =============================================================================
--   snow sql -f setup/06_tasks.sql -D warehouse=COMPUTE_WH
--
--   T_INSURANCE_DBT_ROOT   (06:00 UTC)  dbt source freshness   -> stale feeds stop the graph
--     └─ T_INSURANCE_DBT_BUILD          dbt build (models, tests, snapshots, project health)
--          └─ T_INSURANCE_DBT_DOCS      dbt docs generate (catalog for Snowsight / state)
--   T_SIMULATE_INGEST       (05:30 UTC)  CALL SIMULATE_NEW_DAY()  (stands in for Fivetran/Openflow/etc.)
--
-- Design choices (agenda Module 5):
--   * Tasks live in the same schema as the dbt project object (DBT_DEMO.DBT_PROJECTS).
--   * Owned by DBT_DEMO_TRANSFORMER, the same role as the prod profile target, so the calling role
--     and the profile role are identical. Runs aren't tied to a person: nothing breaks when people leave.
--   * Same warehouse in the task and the profile (env.yml uses CURRENT_WAREHOUSE()), so a run
--     never wakes a second warehouse.
--   * Strictly sequential graph on one project object, so default WRITEBACK is safe. If you add
--     sibling tasks that run the same object in parallel, add WRITEBACK = FALSE to them.
--   * The roots are created SUSPENDED. CD triggers a run with EXECUTE TASK after every deploy;
--     resume the roots to run on schedule:
--       ALTER TASK DBT_DEMO.DBT_PROJECTS.T_SIMULATE_INGEST RESUME;
--       ALTER TASK DBT_DEMO.DBT_PROJECTS.T_INSURANCE_DBT_ROOT RESUME;
-- =============================================================================

USE ROLE DBT_DEMO_TRANSFORMER;
USE SCHEMA DBT_DEMO.DBT_PROJECTS;

-- Changing a graph requires its root to be suspended.
ALTER TASK IF EXISTS T_INSURANCE_DBT_ROOT SUSPEND;

CREATE OR ALTER TASK T_INSURANCE_DBT_ROOT
  WAREHOUSE = <% warehouse %>
  SCHEDULE = 'USING CRON 0 6 * * * UTC'
  USER_TASK_TIMEOUT_MS = 1800000
  SUSPEND_TASK_AFTER_NUM_FAILURES = 3
  COMMENT = 'dbt demo: source freshness gate for the nightly insurance_dbt build'
AS
  EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT
    ARGS = 'source freshness --target prod'
    ENVIRONMENT = 'prod';

CREATE OR ALTER TASK T_INSURANCE_DBT_BUILD
  WAREHOUSE = <% warehouse %>
  USER_TASK_TIMEOUT_MS = 3600000
  COMMENT = 'dbt demo: nightly dbt build of insurance_dbt'
  AFTER T_INSURANCE_DBT_ROOT
AS
  EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT
    ARGS = 'build --target prod'
    ENVIRONMENT = 'prod';

CREATE OR ALTER TASK T_INSURANCE_DBT_DOCS
  WAREHOUSE = <% warehouse %>
  USER_TASK_TIMEOUT_MS = 1800000
  COMMENT = 'dbt demo: refresh dbt docs / catalog artifacts'
  AFTER T_INSURANCE_DBT_BUILD
AS
  EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT
    ARGS = 'docs generate --target prod'
    ENVIRONMENT = 'prod';

CREATE OR ALTER TASK T_SIMULATE_INGEST
  WAREHOUSE = <% warehouse %>
  SCHEDULE = 'USING CRON 30 5 * * * UTC'
  COMMENT = 'dbt demo: lands one business day of synthetic source data'
AS
  CALL DBT_DEMO.DBT_PROJECTS.SIMULATE_NEW_DAY();

-- Child tasks must be resumed or EXECUTE TASK on the root skips them. Roots stay suspended.
ALTER TASK T_INSURANCE_DBT_DOCS RESUME;
ALTER TASK T_INSURANCE_DBT_BUILD RESUME;

-- Who can do what with the graph:
--   deployer  -> OPERATE on the root: CD triggers a run after each deploy (it still runs as TRANSFORMER)
--   developer / observer -> MONITOR: see run history in Snowsight, no ability to run or change it
GRANT OPERATE ON TASK T_INSURANCE_DBT_ROOT TO ROLE DBT_DEMO_DEPLOYER;
GRANT MONITOR ON TASK T_INSURANCE_DBT_ROOT  TO ROLE DBT_DEMO_DEVELOPER;
GRANT MONITOR ON TASK T_INSURANCE_DBT_BUILD TO ROLE DBT_DEMO_DEVELOPER;
GRANT MONITOR ON TASK T_INSURANCE_DBT_DOCS  TO ROLE DBT_DEMO_DEVELOPER;
GRANT MONITOR ON TASK T_INSURANCE_DBT_ROOT  TO ROLE DBT_DEMO_OBSERVER;
GRANT MONITOR ON TASK T_INSURANCE_DBT_BUILD TO ROLE DBT_DEMO_OBSERVER;
GRANT MONITOR ON TASK T_INSURANCE_DBT_DOCS  TO ROLE DBT_DEMO_OBSERVER;

SHOW TASKS IN SCHEMA DBT_DEMO.DBT_PROJECTS;
