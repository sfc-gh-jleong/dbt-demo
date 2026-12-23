-- =============================================================================
-- Runbook: recover a failed production run without rebuilding everything   (Module 5)
-- =============================================================================
-- Run as DBT_DEMO_TRANSFORMER (prod execution role + task owner). On-call engineers with
-- DBT_DEMO_OBSERVER can do steps 1-2 (MONITOR) but not step 4 (no data privileges).
USE ROLE DBT_DEMO_TRANSFORMER;
USE WAREHOUSE COMPUTE_WH;

-- 1. What ran, and what failed? (same history Snowsight shows under Transformation -> dbt Projects)
SELECT query_id, query_start_time, command, args, state, error_message
FROM TABLE(DBT_DEMO.INFORMATION_SCHEMA.DBT_PROJECT_EXECUTION_HISTORY())
WHERE object_name = 'INSURANCE_DBT' AND schema_name = 'DBT_PROJECTS'
ORDER BY query_start_time DESC
LIMIT 10;

-- Which task in the graph failed?
SELECT root_task_name, state, first_error_task_name, first_error_message, scheduled_time
FROM TABLE(DBT_DEMO.INFORMATION_SCHEMA.COMPLETE_TASK_GRAPHS(root_task_name => 'T_INSURANCE_DBT_ROOT'))
ORDER BY scheduled_time DESC
LIMIT 5;

-- 2. Read the dbt log of the failed execution (paste its query id).
SELECT SYSTEM$GET_DBT_LOG('<failed_query_id>');

-- Artifacts of the latest failed run/build (manifest.json, run_results.json):
SELECT SYSTEM$DBT_GET_LAST_FAILED_RUN_TARGET('DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT', 'run,build');

-- 3. Fix the root cause first.
--    * Code bug   -> branch, PR (Slim CI validates it), merge; CD redeploys and reruns everything.
--    * Bad source data -> correct it at the source (or quarantine it), then continue with step 4.

-- 4a. Rerun only the nodes that ERRORED and everything downstream of them.
EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT
  ARGS = 'build --target prod --state ./imports/state --select result:error+'
  ENVIRONMENT = 'prod'
  IMPORTS = ( SYSTEM$DBT_GET_LAST_FAILED_RUN_TARGET('DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT', 'run,build') AS 'state' );

-- 4b. Same, for a specific execution by query id (artifacts are kept 14 days). Note /target.
EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT
  ARGS = 'build --target prod --state ./imports/state/target --select result:error+'
  ENVIRONMENT = 'prod'
  IMPORTS = ( SYSTEM$LOCATE_DBT_ARTIFACTS('<failed_query_id>') AS 'state' );

-- 4c. A failed TEST skips its model's downstream nodes, but result:fail+ won't reach them
--     (tests have no children). Rerun the tested model and everything after it instead, e.g.
--     the bad-currency lab in docs/workshop/05-orchestration.md:
EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT
  ARGS = 'build --target prod --select stg_carrier__commission_statement_lines+'
  ENVIRONMENT = 'prod';

-- 5. Confirm the graph is healthy again on the next scheduled run (or trigger it):
-- EXECUTE TASK DBT_DEMO.DBT_PROJECTS.T_INSURANCE_DBT_ROOT;
