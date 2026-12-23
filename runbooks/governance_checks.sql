-- =============================================================================
-- Governance checks: prove the role model does what we say it does   (Module 4)
-- Run each block; the comment says what should happen.
-- =============================================================================

-- IMPORTANT for live demos: if your user has DEFAULT_SECONDARY_ROLES = ('ALL') (the Snowflake
-- default), every role granted to you stays active after USE ROLE and every check below "works".
-- Turn secondary roles off for this worksheet so each persona has only its own privileges:
USE SECONDARY ROLES NONE;

-- On-call / support: can see run history, logs and artifacts (MONITOR) ...
USE ROLE DBT_DEMO_OBSERVER;
USE WAREHOUSE COMPUTE_WH;
SHOW DBT PROJECTS IN SCHEMA DBT_DEMO.DBT_PROJECTS;                                  -- ok: project listed
SELECT SYSTEM$DBT_GET_LAST_RUN_TARGET('DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT');      -- ok: artifact path
-- ... but no data: artifacts describe the schema, not the rows.
SELECT COUNT(*) FROM DBT_DEMO.FINANCE.FCT_COMMISSION_REVENUE;                       -- FAILS: not authorized
-- ... and can't run it.
EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT ARGS = 'ls';                -- FAILS: no USAGE

-- The CD deployer owns the object but can't read or transform data.
USE ROLE DBT_DEMO_DEPLOYER;
SELECT COUNT(*) FROM DBT_DEMO.RAW_AMS.POLICIES;                                      -- FAILS
SELECT COUNT(*) FROM DBT_DEMO.FINANCE.FCT_COMMISSION_REVENUE;                       -- FAILS

-- CI builds pull requests in DBT_DEMO_CI and can only read the production database.
USE ROLE DBT_DEMO_CI;
SELECT COUNT(*) FROM DBT_DEMO.FINANCE.FCT_COMMISSION_REVENUE;                       -- ok: needed for --defer
CREATE SCHEMA DBT_DEMO.PR_0_SCRATCH;                                                -- FAILS: no CREATE SCHEMA in prod
SHOW SCHEMAS IN DATABASE DBT_DEMO_CI;                                               -- ok: PR_<n>_* schemas of open PRs

-- Analysts only see their domain, granted from the dbt `grants` config in dbt_project.yml.
USE ROLE DBT_DEMO_FINANCE_ANALYST;
SELECT COUNT(*) FROM DBT_DEMO.FINANCE.FCT_COMMISSION_REVENUE;                       -- ok
SELECT COUNT(*) FROM DBT_DEMO.COMPLIANCE.FCT_PRODUCER_LICENSE_COMPLIANCE;           -- FAILS
SELECT COUNT(*) FROM DBT_DEMO.STAGING.STG_AMS__CLIENTS;                             -- FAILS: staging is engineering-only

USE ROLE DBT_DEMO_SALES_ANALYST;
SELECT COUNT(*) FROM DBT_DEMO.SALES.AGG_PRODUCER_SCORECARD;                         -- ok
SELECT COUNT(*) FROM DBT_DEMO.FINANCE.FCT_COMMISSION_REVENUE;                       -- FAILS

-- Who has access to what (run as an admin):
USE ROLE DBT_DEMO_ADMIN;
SHOW GRANTS ON DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT;
SHOW GRANTS ON TABLE DBT_DEMO.FINANCE.FCT_COMMISSION_REVENUE;
SHOW GRANTS TO ROLE DBT_DEMO_DEPLOYER;
