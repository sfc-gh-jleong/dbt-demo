-- =============================================================================
-- 02 · CI/CD service users (GitHub OIDC workload identity)   (Workshop Modules 3 + 4)
-- =============================================================================
--   snow sql -f setup/02_service_users.sql \
--     -D github_owner=<org-or-user> -D github_owner_id=<numeric id> \
--     -D github_repo=<repo>         -D github_repo_id=<numeric id>  \
--     -D warehouse=COMPUTE_WH
--
-- Find the numeric IDs with:  gh api repos/<owner>/<repo> --jq '.owner.id, .id'
--
-- No passwords, keys or PATs are stored anywhere: GitHub issues a short-lived OIDC
-- token per workflow run and Snowflake validates it against the SUBJECT below.
-- The SUBJECT pins each user to ONE GitHub environment:
--   SVC_DBT_DEMO_GH_CI      <- jobs that declare `environment: ci`   (pull requests)
--   SVC_DBT_DEMO_GH_DEPLOY  <- jobs that declare `environment: prod` (merge to main,
--                              protected by required reviewers in GitHub)
-- Repositories created before 2026-07-15 may still emit the older subject format
-- 'repo:<owner>/<repo>:environment:<env>'. If login fails with error 394729, switch formats.
-- =============================================================================

USE ROLE SECURITYADMIN;

-- GitHub-hosted runners come from a large, changing IP range. Snowflake maintains it as a
-- managed network rule, so the service users get a user-level policy that allows only it
-- (a user-level policy takes precedence over the account-level policy).
CREATE NETWORK POLICY IF NOT EXISTS DBT_DEMO_GITHUB_ACTIONS_POLICY
  ALLOWED_NETWORK_RULE_LIST = ('SNOWFLAKE.NETWORK_SECURITY.GITHUBACTIONS_GLOBAL')
  COMMENT = 'dbt demo: allow GitHub-hosted Actions runners only';

-- ---------- CI service user ----------
CREATE USER IF NOT EXISTS SVC_DBT_DEMO_GH_CI
  TYPE = SERVICE
  WORKLOAD_IDENTITY = (
    TYPE = OIDC
    ISSUER = 'https://token.actions.githubusercontent.com'
    SUBJECT = 'repo:<% github_owner %>@<% github_owner_id %>/<% github_repo %>@<% github_repo_id %>:environment:ci'
  )
  DEFAULT_ROLE = DBT_DEMO_CI
  DEFAULT_WAREHOUSE = <% warehouse %>
  COMMENT = 'dbt demo: GitHub Actions CI (pull requests)';

-- Re-apply properties so re-running the script picks up changes.
ALTER USER SVC_DBT_DEMO_GH_CI SET
  WORKLOAD_IDENTITY = (
    TYPE = OIDC
    ISSUER = 'https://token.actions.githubusercontent.com'
    SUBJECT = 'repo:<% github_owner %>@<% github_owner_id %>/<% github_repo %>@<% github_repo_id %>:environment:ci'
  );
ALTER USER SVC_DBT_DEMO_GH_CI SET NETWORK_POLICY = DBT_DEMO_GITHUB_ACTIONS_POLICY;
GRANT ROLE DBT_DEMO_CI TO USER SVC_DBT_DEMO_GH_CI;

-- ---------- CD (deploy) service user ----------
CREATE USER IF NOT EXISTS SVC_DBT_DEMO_GH_DEPLOY
  TYPE = SERVICE
  WORKLOAD_IDENTITY = (
    TYPE = OIDC
    ISSUER = 'https://token.actions.githubusercontent.com'
    SUBJECT = 'repo:<% github_owner %>@<% github_owner_id %>/<% github_repo %>@<% github_repo_id %>:environment:prod'
  )
  DEFAULT_ROLE = DBT_DEMO_DEPLOYER
  COMMENT = 'dbt demo: GitHub Actions CD (merge to main)';

ALTER USER SVC_DBT_DEMO_GH_DEPLOY SET
  WORKLOAD_IDENTITY = (
    TYPE = OIDC
    ISSUER = 'https://token.actions.githubusercontent.com'
    SUBJECT = 'repo:<% github_owner %>@<% github_owner_id %>/<% github_repo %>@<% github_repo_id %>:environment:prod'
  );
ALTER USER SVC_DBT_DEMO_GH_DEPLOY SET NETWORK_POLICY = DBT_DEMO_GITHUB_ACTIONS_POLICY;
GRANT ROLE DBT_DEMO_DEPLOYER TO USER SVC_DBT_DEMO_GH_DEPLOY;

-- ---------- Authentication policy: GitHub OIDC only ----------
-- Many accounts set an account-level policy FOR ALL SERVICE USERS that allows only key pair or PAT,
-- which rejects these users with error 390202 (AUTHN_POLICY_AUTHN_ATTEMPT_REJECTED). A user-level
-- policy takes precedence, so give both users one that allows exactly one way in: a workload identity
-- token from GitHub's OIDC issuer. No password, key pair or PAT can ever be used for these users.
USE ROLE ACCOUNTADMIN;
CREATE AUTHENTICATION POLICY IF NOT EXISTS DBT_DEMO.DBT_PROJECTS.GITHUB_OIDC_ONLY
  AUTHENTICATION_METHODS = ('WORKLOAD_IDENTITY')
  WORKLOAD_IDENTITY_POLICY = (
    ALLOWED_PROVIDERS = (OIDC)
    ALLOWED_OIDC_ISSUERS = ('https://token.actions.githubusercontent.com')
  )
  COMMENT = 'dbt demo: GitHub Actions service users authenticate with GitHub OIDC only';
ALTER USER SVC_DBT_DEMO_GH_CI     SET AUTHENTICATION POLICY DBT_DEMO.DBT_PROJECTS.GITHUB_OIDC_ONLY FORCE;
ALTER USER SVC_DBT_DEMO_GH_DEPLOY SET AUTHENTICATION POLICY DBT_DEMO.DBT_PROJECTS.GITHUB_OIDC_ONLY FORCE;

-- Verify
SHOW USERS LIKE 'SVC_DBT_DEMO_GH_%';
