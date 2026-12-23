-- =============================================================================
-- 03 · External access for `dbt deps`                     (Workshop Modules 1 + 4)
-- =============================================================================
--   snow sql -f setup/03_external_access.sql
--
-- Who needs this?
--   * Developers running `dbt deps` in Snowsight Workspaces (select the EAI on the run).
--   * Anyone who deploys with auto-compile ON, or runs `EXECUTE DBT PROJECT ... ARGS='deps'`.
-- The GitHub Actions pipelines do NOT need it: they run `dbt deps` on the runner and
-- deploy the project with dbt_packages/ included (see .github/workflows).
--
-- Never CREATE OR REPLACE an existing network rule / EAI: other projects may depend on it.
-- =============================================================================

USE ROLE DBT_DEMO_ADMIN;
CREATE NETWORK RULE IF NOT EXISTS DBT_DEMO.DBT_PROJECTS.DBT_DEPS_EGRESS_RULE
  MODE = EGRESS
  TYPE = HOST_PORT
  VALUE_LIST = ('hub.getdbt.com', 'codeload.github.com', 'github.com')
  COMMENT = 'dbt demo: dbt package hub + GitHub tarballs';

USE ROLE ACCOUNTADMIN;
CREATE EXTERNAL ACCESS INTEGRATION IF NOT EXISTS DBT_DEMO_DEPS_EAI
  ALLOWED_NETWORK_RULES = (DBT_DEMO.DBT_PROJECTS.DBT_DEPS_EGRESS_RULE)
  ENABLED = TRUE
  COMMENT = 'dbt demo: lets dbt deps download public packages';

GRANT USAGE ON INTEGRATION DBT_DEMO_DEPS_EAI TO ROLE DBT_DEMO_ADMIN;
GRANT USAGE ON INTEGRATION DBT_DEMO_DEPS_EAI TO ROLE DBT_DEMO_DEVELOPER;
GRANT USAGE ON INTEGRATION DBT_DEMO_DEPS_EAI TO ROLE DBT_DEMO_TRANSFORMER;
