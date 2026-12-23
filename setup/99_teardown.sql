-- =============================================================================
-- 99 · Remove everything this demo created
-- =============================================================================
--   snow sql -f setup/99_teardown.sql
USE ROLE ACCOUNTADMIN;

-- Users first: their authentication policy lives in DBT_DEMO and can't be dropped while attached.
DROP USER IF EXISTS SVC_DBT_DEMO_GH_CI;
DROP USER IF EXISTS SVC_DBT_DEMO_GH_DEPLOY;
DROP NETWORK POLICY IF EXISTS DBT_DEMO_GITHUB_ACTIONS_POLICY;

DROP DATABASE IF EXISTS DBT_DEMO;          -- data, dbt project objects, tasks, agent, auth policy
DROP DATABASE IF EXISTS DBT_DEMO_CI;       -- pull-request environments
DROP INTEGRATION IF EXISTS DBT_DEMO_DEPS_EAI;

DROP ROLE IF EXISTS DBT_DEMO_FINANCE_ANALYST;
DROP ROLE IF EXISTS DBT_DEMO_SALES_ANALYST;
DROP ROLE IF EXISTS DBT_DEMO_CLAIMS_ANALYST;
DROP ROLE IF EXISTS DBT_DEMO_COMPLIANCE_ANALYST;
DROP ROLE IF EXISTS DBT_DEMO_OBSERVER;
DROP ROLE IF EXISTS DBT_DEMO_DEVELOPER;
DROP ROLE IF EXISTS DBT_DEMO_CI;
DROP ROLE IF EXISTS DBT_DEMO_TRANSFORMER;
DROP ROLE IF EXISTS DBT_DEMO_DEPLOYER;
DROP ROLE IF EXISTS DBT_DEMO_ADMIN;
