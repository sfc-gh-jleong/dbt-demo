-- Drops everything a pull request created (run by pr_cleanup.yml as DBT_DEMO_CI):
--   * the tester dbt project object DBT_DEMO_CI.DBT_PROJECTS.INSURANCE_DBT_PR_<n>
--   * schemas DBT_DEMO_CI.PR_<n> and PR_<n>_* (exact prefix match, so PR_1 never touches PR_10_*)
-- Only DBT_DEMO_CI is touched: the CI role has no write privileges in the production database.
--   snow sql -f deploy/drop_pr_environment.sql -D pr_number=42

DROP DBT PROJECT IF EXISTS DBT_DEMO_CI.DBT_PROJECTS.INSURANCE_DBT_PR_<% pr_number %>;

EXECUTE IMMEDIATE $$
DECLARE
  prefix VARCHAR DEFAULT 'PR_<% pr_number %>';
  dropped INTEGER DEFAULT 0;
  schemas CURSOR FOR
    SELECT schema_name
    FROM DBT_DEMO_CI.INFORMATION_SCHEMA.SCHEMATA
    WHERE schema_name = ? OR STARTSWITH(schema_name, ?);
BEGIN
  OPEN schemas USING (prefix, prefix || '_');
  FOR s IN schemas DO
    EXECUTE IMMEDIATE 'DROP SCHEMA IF EXISTS DBT_DEMO_CI.' || s.schema_name || ' CASCADE';
    dropped := dropped + 1;
  END FOR;
  RETURN dropped || ' schema(s) dropped for ' || prefix;
END;
$$;
