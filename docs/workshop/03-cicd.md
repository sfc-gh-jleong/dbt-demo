# Module 3 · CI/CD: a solid starting point (45 min)

> Every production change goes through a pipeline. Don't deploy to prod from Workspaces or through a
> Git repository stage shortcut. Keep those paths for dev objects.

```
feature branch ─► PR ─► CI: lint ─► deploy tester object (--no-auto-compile)
                          ─► Slim CI: build state:modified+ --defer --state (prod artifacts)
                          ─► project health gate (dbt_project_evaluator --warn-error)
               ─► checks green + review ─► merge ─► CD: merged-PR gate ─► deploy prod object ─► EXECUTE TASK ─► wait
PR closed ─► cleanup: drop tester object + PR_<n>_* schemas (all in DBT_DEMO_CI)
```

## The workflows

| Workflow | Trigger | Runs as | What it does |
|---|---|---|---|
| [`incoming_pr.yml`](../../.github/workflows/incoming_pr.yml) | PR to `main` opened / updated / reopened | `SVC_DBT_DEMO_GH_CI` → `DBT_DEMO_CI` (env `ci`) | Lint; deploy `DBT_DEMO_CI.DBT_PROJECTS.INSURANCE_DBT_PR_<n>`; Slim CI build into `DBT_DEMO_CI.PR_<n>_*`; evaluator gate. |
| [`pr_merged.yml`](../../.github/workflows/pr_merged.yml) | commit merged to `main` from a PR, or manual | `SVC_DBT_DEMO_GH_DEPLOY` → `DBT_DEMO_DEPLOYER` (env `prod`) | Gate (merged PR?); `snow dbt deploy INSURANCE_DBT --no-auto-compile`; grants; `EXECUTE TASK`; wait for the graph. |
| [`pr_cleanup.yml`](../../.github/workflows/pr_cleanup.yml) | PR closed (merged or not) | `DBT_DEMO_CI` | Drops the PR's tester object and schemas in `DBT_DEMO_CI`. |

The file names and step layout follow Snowflake's
[CI/CD tutorial](https://docs.snowflake.com/en/user-guide/tutorials/dbt-projects-on-snowflake-ci-cd-tutorial)
(`incoming_pr.yml` / `pr_merged.yml`). Two deliberate differences:

* **Production triggers on `push` to `main`, not `pull_request: closed`.** A closed-PR run executes in the
  context of the PR's *source* branch, so the `prod` environment's "only `main`" deployment-branch rule
  would reject it. The `Check source` job keeps the tutorial's behaviour: it looks up the PR the commit
  was merged from and skips the deploy for a direct push. Starting the workflow by hand is the escape hatch
  for redeploys, and the `prod` environment still limits it to `main`.
* **CI has no paths filter.** A path-filtered workflow never reports a status, so a docs-only PR would
  wait forever on the required checks. Instead, `Slim CI build` checks whether `insurance_dbt/` changed and,
  if not, skips the Snowflake steps and passes without using a warehouse.

Key details:

* **Authentication is OIDC.** GitHub issues a short-lived token per job, and Snowflake trusts it only for
  this repository *and* this GitHub environment (`SUBJECT = repo:<owner>@<id>/<repo>@<id>:environment:ci`).
  There are no stored secrets. A user-level network policy allows GitHub-hosted runners via the
  Snowflake-managed rule `SNOWFLAKE.NETWORK_SECURITY.GITHUBACTIONS_GLOBAL`. See `setup/02_service_users.sql`.
* **Packages are installed on the runner** (`dbt deps`, pinned by `package-lock.yml`) and deployed with
  the project, so the pipeline doesn't need an external access integration.
* **`--no-auto-compile`**: deploying doesn't compile, which is cheap and needs no data privileges. Compilation
  happens in the run, under the profile role.
* **State comes from the last successful prod run**: `SYSTEM$DBT_GET_LAST_SUCCESSFUL_RUN_TARGET`, mounted with
  `--import "... as state"` and read with `--state ./imports/state`. The CI role needs **MONITOR** on the
  prod object, and there has to be a successful prod run in the last 14 days; otherwise CI falls back to a full build.
* **Isolation in a separate database**: the `ci` profile target writes to `DBT_DEMO_CI`, and
  `ENV_VARS DBT_SCHEMA_PREFIX=PR_<n>` sends every write to `DBT_DEMO_CI.PR_<n>_*`. Per-PR concurrency groups
  cancel superseded runs. The CI role can create schemas only in `DBT_DEMO_CI`; in `DBT_DEMO` it can only read
  (raw sources and the prod relations it defers to), so a pipeline can't create or change anything in
  production. Sources pin `database: DBT_DEMO`, and deferred refs use prod's fully qualified names, so
  one compiled query writes to `DBT_DEMO_CI` and reads `DBT_DEMO`.
* **Why not a clone per PR?** Snowflake's Slim CI tutorial clones the production database for each PR. That
  gives changed incremental models real existing data, but CI then needs `CREATE DATABASE` on the account.
  Here a changed incremental model builds from scratch in its PR schema instead.
* **CD redeploys the live version and keeps run history.** Never use `--force` (`CREATE OR REPLACE`), because
  Slim CI and recovery depend on that history.
* **Deploy ≠ run.** The deployer can redeploy and trigger the task, but the task runs as `DBT_DEMO_TRANSFORMER`.

Multi-account variant (from the agenda): point CI at a staging account and CD at prod with inline CLI
overrides, for example `snow dbt deploy … --account my_org-production --role svc_dbt_deploy`. Use one OIDC
service user per account.

## Hands-on

1. **Configure the CI service user.** Walk through `setup/02_service_users.sql`. Show the numeric-id subject
   and the GitHub environments (*Settings → Environments*: `ci`, and `prod` with a required reviewer).
2. **Branch protection.** Under *Settings → Branches → main*, require `Lint SQL` and `Slim CI build`.
3. **Open a PR from `exercise/add-model`.** It adds `marts/finance/agg_premium_by_state` with tests. In the
   *Slim CI build* step, only the new model and its tests build. Everything upstream is deferred to
   prod. Check the job summary and `DBT_DEMO_CI.PR_<n>_FINANCE`, then open the compiled SQL in Query
   History: it creates `DBT_DEMO_CI.PR_<n>_FINANCE.agg_premium_by_state` from
   `DBT_DEMO.POLICY.fct_policy_transactions` and `DBT_DEMO.CORE.dim_geography`.
4. **Open a PR from `exercise/failing-test`.** It introduces a bug in the producer split math. The unit test
   `test_producer_split_math` fails, the check goes red, and branch protection blocks the merge.
5. **Merge the add-model PR.** The CD run waits for the `prod` reviewer. Approve it, watch the deploy, and
   watch `EXECUTE TASK` and the wait step. Then check `DBT_DEMO.FINANCE.AGG_PREMIUM_BY_STATE` exists.
   `pr_cleanup` has already dropped `DBT_DEMO_CI.PR_<n>_*`.
6. **Look at the deploy metadata:**
   ```sql
   SHOW DBT PROJECTS LIKE 'INSURANCE_DBT' IN SCHEMA DBT_DEMO.DBT_PROJECTS;  -- last_deployed_from: commit + branch
   SHOW DBT PROJECTS IN SCHEMA DBT_DEMO_CI.DBT_PROJECTS;                   -- tester objects of open PRs
   ```

> **Tip:** to try a change without opening a PR, deploy your own dev object from your workspace
> (*Connect → Deploy dbt project* into `DBT_DEMO_CI.DBT_PROJECTS`). Developers have `CREATE DBT PROJECT` there.
