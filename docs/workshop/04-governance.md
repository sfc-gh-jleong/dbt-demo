# Module 4 · Governance & security (35 min)

> Permission to *run* a pipeline is separate from permission to *read* its output. Design both on purpose.

## Role model

| Role | Who / what uses it | Can | Can't |
|---|---|---|---|
| `DBT_DEMO_ADMIN` | Platform team | Own `DBT_DEMO`, raw data, platform schemas | n/a |
| `DBT_DEMO_DEPLOYER` | CD pipeline (`SVC_DBT_DEMO_GH_DEPLOY`) | Create and redeploy the prod object (owns it), grant on it, trigger the root task | Read or write any data |
| `DBT_DEMO_TRANSFORMER` | Prod profile target and task owner | Read raw, own and write prod schemas, run the project | Deploy code |
| `DBT_DEMO_CI` | CI pipeline (`SVC_DBT_DEMO_GH_CI`) | Create `PR_*` schemas and tester objects in the `DBT_DEMO_CI` database, read prod for defer, MONITOR prod | Create or write anything in `DBT_DEMO` |
| `DBT_DEMO_DEVELOPER` | Engineers in Workspaces | Create `DEV_*` schemas, read raw and prod, MONITOR prod, read PR output and deploy dev objects in `DBT_DEMO_CI` | Write prod |
| `DBT_DEMO_OBSERVER` | On-call / support | MONITOR on the project and tasks: runs, logs, artifacts | SELECT any data, run the project |
| `DBT_DEMO_*_ANALYST` | Finance, sales, claims, compliance | SELECT on their domain schemas (+ `CORE`, `REPORTING`) | See other domains, staging, intermediate |

All roles roll up to `DBT_DEMO_ADMIN`, which rolls up to `SYSADMIN` (`setup/00_roles_and_warehouse.sql`).

## The two-role execution model

When you run `EXECUTE DBT PROJECT`, two roles matter:

1. **The calling role** (your session, or the task owner) needs `USAGE` on the project object and the warehouse.
2. **The profile role** (`role:` in the selected target) decides what dbt can touch.

A run can do only what *both* roles allow. In prod they're the same role (`DBT_DEMO_TRANSFORMER` owns the
tasks and is the `prod` target role), which keeps reasoning simple. In `dev` the profile role is
`CURRENT_ROLE()`, so it collapses to one role as well.

## Where each grant comes from

| Grant | Managed in |
|---|---|
| Schema USAGE per role and domain | `setup/01_database_and_schemas.sql` |
| `SELECT` on every model | **dbt `grants` config** in `dbt_project.yml`. It's in code, reviewed in PRs, and re-applied on every build. Engineering roles get it project-wide; analysts get `+select` per domain folder. |
| `SELECT` on the semantic view | `post_hook` on `sem_agency_commissions` (the package doesn't apply `grants`) |
| `USAGE` / `MONITOR` on the project object | `deploy/post_deploy_grants.sql`, run by CD as the object owner |
| `OPERATE` / `MONITOR` on tasks | `setup/06_tasks.sql` |
| Service users, OIDC subjects, network policy | `setup/02_service_users.sql` |

**Visibility without data access:** MONITOR exposes the manifest, run history and artifacts. Artifacts
describe the *schema*, not the rows, so on-call engineers can debug prod without being able to read prod data.

**Data minimization:** `dim_client` deliberately drops email, phone and date of birth (it has an age band
instead). PII stays in `STAGING`, which only engineering roles can read. Masking and row access policies are
the next step (see the optional topic below).

**Secrets:** none are used. OIDC replaces CI credentials, and public packages need no tokens. For private Git
packages, store the token as a Snowflake `SECRET` and reference it from `env.yml` `secrets:` as
`DBT_ENV_SECRET_GIT_TOKEN` (never in `ENV_VARS`, which shows up in query history).

## Hands-on

> **Before you start:** run `USE SECONDARY ROLES NONE;` in your worksheet. With the default
> `DEFAULT_SECONDARY_ROLES = ('ALL')`, every role granted to you stays active after `USE ROLE`, and
> every "should fail" check below would succeed.

1. **Create the role hierarchy:** walk through `setup/00` and `setup/01`, then:
   ```sql
   SHOW GRANTS TO ROLE DBT_DEMO_DEPLOYER;
   SHOW GRANTS ON DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT;
   ```
2. **Service user with least privilege:** `DESC USER SVC_DBT_DEMO_GH_CI;` shows `TYPE=SERVICE`, no password,
   workload identity, and the network policy.
3. **MONITOR without SELECT.** Run [`runbooks/governance_checks.sql`](../../runbooks/governance_checks.sql)
   block by block. As `DBT_DEMO_OBSERVER` you can list the project and read its artifacts, but
   `SELECT … FROM FINANCE.FCT_COMMISSION_REVENUE` fails and `EXECUTE DBT PROJECT` fails.
4. **Grants as code.** Add `DBT_DEMO_CLAIMS_ANALYST` to `marts.policy.+grants.+select` in `dbt_project.yml`
   and open a PR. After merge and CD, `SHOW GRANTS ON TABLE DBT_DEMO.POLICY.FCT_RENEWALS` shows the new grant.
5. **AI respects RBAC.** Ask the *Agency Commissions Analyst* agent a question as `DBT_DEMO_FINANCE_ANALYST`
   (it answers), then as `DBT_DEMO_SALES_ANALYST` (it can't read the finance marts underneath the semantic view).
