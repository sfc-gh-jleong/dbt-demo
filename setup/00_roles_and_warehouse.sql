-- =============================================================================
-- 00 · Role hierarchy and warehouse access              (Workshop Module 4)
-- =============================================================================
-- Run as a user who can use SECURITYADMIN and ACCOUNTADMIN.
--   snow sql -f setup/00_roles_and_warehouse.sql -D warehouse=COMPUTE_WH -D admin_user=<YOUR_USER>
--
-- Separation of duties:
--   DBT_DEMO_ADMIN        platform owner: owns DBT_DEMO, raw data, platform schemas
--   DBT_DEMO_DEPLOYER     CD pipeline only: creates/redeploys the prod dbt project object,
--                         can trigger the task graph, but cannot read or write data
--   DBT_DEMO_TRANSFORMER  prod profile role + task owner: the only role that writes prod models
--   DBT_DEMO_CI           CI pipeline: writes only to DBT_DEMO_CI (per-PR schemas + tester objects), reads prod for defer
--   DBT_DEMO_DEVELOPER    engineers in Workspaces: personal DEV_<user>_* schemas
--   DBT_DEMO_OBSERVER     on-call/support: MONITOR on the project (logs, artifacts), no SELECT
--   DBT_DEMO_*_ANALYST    consumers: SELECT on their domain marts (granted from dbt `grants`)
-- =============================================================================

USE ROLE SECURITYADMIN;

CREATE ROLE IF NOT EXISTS DBT_DEMO_ADMIN        COMMENT = 'dbt demo: platform owner of DBT_DEMO';
CREATE ROLE IF NOT EXISTS DBT_DEMO_DEPLOYER     COMMENT = 'dbt demo: CD deploy-only role (no data access)';
CREATE ROLE IF NOT EXISTS DBT_DEMO_TRANSFORMER  COMMENT = 'dbt demo: prod execution role and task owner';
CREATE ROLE IF NOT EXISTS DBT_DEMO_CI           COMMENT = 'dbt demo: CI role for per-PR Slim CI builds';
CREATE ROLE IF NOT EXISTS DBT_DEMO_DEVELOPER    COMMENT = 'dbt demo: developers working in Workspaces';
CREATE ROLE IF NOT EXISTS DBT_DEMO_OBSERVER     COMMENT = 'dbt demo: MONITOR-only visibility into runs';

CREATE ROLE IF NOT EXISTS DBT_DEMO_FINANCE_ANALYST    COMMENT = 'dbt demo: finance + commissions marts';
CREATE ROLE IF NOT EXISTS DBT_DEMO_SALES_ANALYST      COMMENT = 'dbt demo: sales + policy marts';
CREATE ROLE IF NOT EXISTS DBT_DEMO_CLAIMS_ANALYST     COMMENT = 'dbt demo: claims marts';
CREATE ROLE IF NOT EXISTS DBT_DEMO_COMPLIANCE_ANALYST COMMENT = 'dbt demo: producer licensing compliance';

-- Hierarchy: every demo role rolls up to DBT_DEMO_ADMIN, which rolls up to SYSADMIN.
GRANT ROLE DBT_DEMO_DEPLOYER          TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_TRANSFORMER       TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_CI                TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_DEVELOPER         TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_OBSERVER          TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_FINANCE_ANALYST   TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_SALES_ANALYST     TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_CLAIMS_ANALYST    TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_COMPLIANCE_ANALYST TO ROLE DBT_DEMO_ADMIN;
GRANT ROLE DBT_DEMO_ADMIN             TO ROLE SYSADMIN;

-- The presenter gets every role so the hands-on labs can USE ROLE each persona.
GRANT ROLE DBT_DEMO_ADMIN              TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_DEPLOYER           TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_TRANSFORMER        TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_CI                 TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_DEVELOPER          TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_OBSERVER           TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_FINANCE_ANALYST    TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_SALES_ANALYST      TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_CLAIMS_ANALYST     TO USER <% admin_user %>;
GRANT ROLE DBT_DEMO_COMPLIANCE_ANALYST TO USER <% admin_user %>;

-- Account-level: the task owner needs the global EXECUTE TASK privilege.
GRANT EXECUTE TASK ON ACCOUNT TO ROLE DBT_DEMO_TRANSFORMER;

-- Warehouse: every role that runs SQL needs USAGE. The deployer uses it only to poll the task
-- graph it triggers after a deploy (INFORMATION_SCHEMA functions need a warehouse); it has no
-- privileges on any data, so it still can't read or transform anything.
-- Cost tip (agenda Module 5): a dedicated dbt warehouse should use AUTO_SUSPEND = 60, AUTO_RESUME = TRUE.
USE ROLE ACCOUNTADMIN;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_ADMIN;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_DEPLOYER;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_TRANSFORMER;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_CI;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_DEVELOPER;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_OBSERVER;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_FINANCE_ANALYST;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_SALES_ANALYST;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_CLAIMS_ANALYST;
GRANT USAGE ON WAREHOUSE <% warehouse %> TO ROLE DBT_DEMO_COMPLIANCE_ANALYST;
