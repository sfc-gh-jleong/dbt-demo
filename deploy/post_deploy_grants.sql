-- Run by the CD pipeline as DBT_DEMO_DEPLOYER (owner of the prod dbt project object) after every
-- deploy. Idempotent. Separates "who can run it" from "who can see it":
--   USAGE   -> the task owner (DBT_DEMO_TRANSFORMER) can EXECUTE DBT PROJECT
--   MONITOR -> CI (Slim CI state), developers and on-call can read run history, logs and artifacts
--              without any access to the data the project produces.
GRANT USAGE ON DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT TO ROLE DBT_DEMO_TRANSFORMER;
GRANT MONITOR ON DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT TO ROLE DBT_DEMO_CI;
GRANT MONITOR ON DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT TO ROLE DBT_DEMO_DEVELOPER;
GRANT MONITOR ON DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT TO ROLE DBT_DEMO_OBSERVER;
-- The task owner also recovers failed runs (SYSTEM$DBT_GET_LAST_FAILED_RUN_TARGET needs MONITOR).
GRANT MONITOR ON DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT TO ROLE DBT_DEMO_TRANSFORMER;
