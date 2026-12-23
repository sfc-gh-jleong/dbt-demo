# dbt Projects on Snowflake: SDLC reference implementation

A 100-model dbt project for an **insurance agency network**, plus everything around it that a team
needs to run dbt in production on Snowflake: environments, Slim CI, CD, a least-privilege role
model, a scheduled task graph, failure recovery and an AI agent on top. Everything runs natively in
Snowflake as a **dbt project object**: no dbt servers, no Airflow workers, no per-laptop dbt installs.

It accompanies the half-day workshop *The dbt Software Development Lifecycle on Snowflake*; each
agenda module maps to a folder in this repo and a lab guide in [`docs/workshop`](docs/workshop).

```mermaid
flowchart LR
  subgraph GitHub
    dev[feature branch] -->|pull request| ci[CI: lint, Slim CI, project health]
    ci -->|merge to main| cd[CD: deploy prod object]
  end
  subgraph Prod[Snowflake · DBT_DEMO · production]
    raw[(RAW_* sources)] --> obj{{dbt project object<br/>DBT_PROJECTS.INSURANCE_DBT}}
    obj --> marts[(STAGING → INTERMEDIATE → marts → REPORTING)]
    task[[Task graph: freshness → build → docs]] --> obj
    marts --> sv[/semantic view/] --> agent([Snowflake Intelligence agent])
  end
  subgraph CIDB[Snowflake · DBT_DEMO_CI · pull requests]
    tester{{tester object per PR<br/>DBT_PROJECTS.INSURANCE_DBT_PR_n}} --> pr[(PR_n_* schemas)]
  end
  ci -->|OIDC · DBT_DEMO_CI| tester
  tester -. state from prod run .-> obj
  pr -. defer: read unchanged models .-> marts
  cd -->|OIDC · DBT_DEMO_DEPLOYER| obj
  cd -->|EXECUTE TASK| task
```

## What's inside

| | |
|---|---|
| **Domain** | 50 agencies, 150 branches, 1,000 producers, ~100K clients, ~186K policy terms, 25 carriers and their monthly commission statements. The data is synthetic and generated in Snowflake. |
| **Models** | **100**: 35 staging, 28 intermediate, 31 marts, 6 reporting (including a semantic view). Also 3 SCD2 snapshots, 419 data tests (including 3 singular tests) and 3 unit tests. 13 public models have enforced contracts. |
| **Environments** | `dev` writes to `DEV_<USER>_*` schemas and `prod` to unprefixed schemas in `DBT_DEMO`. `ci` writes to `PR_<n>_*` schemas in a separate `DBT_DEMO_CI` database, where the CI role can write and production is read-only to it. See [`env.yml`](insurance_dbt/env.yml) and [`generate_schema_name`](insurance_dbt/macros/generate_schema_name.sql). |
| **CI** | sqlfluff runs first. Then a per-PR tester object is deployed and only `state:modified+` is built, deferring to the latest successful prod run. Finally, `dbt_project_evaluator` runs as a `--warn-error` gate. |
| **CD** | Runs only for commits merged from a pull request (or started by hand). The deploy-only role redeploys the prod object's live version, then triggers the task graph, which runs as the transformer role. |
| **Auth** | GitHub OIDC workload identity. No passwords, keys or PATs are stored in GitHub. |
| **Governance** | Separate roles for deploying, transforming, CI, development, observing and each analyst domain. `SELECT` is granted from dbt `grants` config, and the observer role has MONITOR without data access. |
| **Ops** | Snowflake task graph (freshness → build → docs), [failed-run recovery runbook](runbooks/recover_failed_run.sql), cost attribution through JSON query tags. |
| **AI** | Semantic view built with `dbt_semantic_view`, and a Cortex Agent ("Agency Commissions Analyst") that respects the same RBAC. |

## Repository layout

```
setup/                  one-time account setup (run in order; idempotent)
  00_roles_and_warehouse.sql   role hierarchy, warehouse grants
  01_database_and_schemas.sql  DBT_DEMO + DBT_DEMO_CI, schemas, schema-level grants
  02_service_users.sql         GitHub OIDC service users + network policy
  03_external_access.sql       EAI for `dbt deps` in Workspaces
  04_raw_data_generator.sql    35 raw tables across 7 source systems
  05_simulate_new_day.sql      procedure that lands one more business day of data
  06_tasks.sql                 production task graph
  07_intelligence_agent.sql    Cortex Agent over the semantic view (after first prod build)
  99_teardown.sql              remove everything
  bootstrap.sh                 runs 00–06 in one go
insurance_dbt/          the dbt project (this folder is what gets deployed)
  dbt_project.yml            folder-level configs: schema, materialization, tags, groups, grants
  dbt_projects_profiles.yml  dev / ci / prod targets (no credentials)
  env.yml                    dev / ci / prod SQL environment variables
  packages.yml, package-lock.yml, selectors.yml, .sqlfluff
  models/staging/<source>/   stg_ models + sources (freshness) + tests
  models/intermediate/<domain>/
  models/marts/<domain>/     core, finance, commissions, policy, claims, sales, compliance
  models/reporting/          rpt_ models + sem_agency_commissions (semantic view)
  snapshots/ tests/ analyses/ macros/
.github/workflows/      incoming_pr.yml · pr_merged.yml · pr_cleanup.yml
deploy/                 scripts the pipelines call (grants, PR cleanup, wait for task graph)
runbooks/               recover_failed_run.sql · governance_checks.sql
docs/workshop/          one lab guide per workshop module
```

## Quickstart

**Prerequisites:** a Snowflake account where you can use `ACCOUNTADMIN`, a warehouse, the
[Snowflake CLI](https://docs.snowflake.com/en/developer-guide/snowflake-cli/index) 3.16+, the GitHub
CLI, and your own copy of this repository.

1. **Set up Snowflake** (about 2 minutes):
   ```bash
   GITHUB_REPO=<owner>/<repo> WAREHOUSE=COMPUTE_WH ./setup/bootstrap.sh <snow-connection-name>
   ```
   This creates roles, `DBT_DEMO`, the OIDC service users bound to *your* repository's numeric ids,
   the raw data, the simulator procedure and the (suspended) task graph.
2. **Configure GitHub** (Settings of your repository):
   * **Environments**: `ci`, and `prod` with *Required reviewers*, limited to the `main` branch.
   * **Actions → Variables**: `SNOWFLAKE_ACCOUNT` = `<orgname>-<accountname>`, `SNOWFLAKE_WAREHOUSE` = your warehouse.
   * **Branch protection** on `main`: require the `Lint SQL` and `Slim CI build` checks.
3. **Deploy**: run the *PR merged · deploy to production* workflow by hand once (*Actions → Run workflow*
   on `main`). After that, every merged pull request deploys. CD creates
   `DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT` and runs the first production build (~3 minutes).
4. **Add the agent**: `snow sql -f setup/07_intelligence_agent.sql -D warehouse=COMPUTE_WH`
5. **Open a pull request** (try `exercise/add-model`) and watch Slim CI build only what changed.

To develop in **Snowsight Workspaces**, create a workspace from your Git repository, open
`insurance_dbt`, pick the `dev` profile target and `dev` environment, and run `dbt build`. Your models
land in `DEV_<YOUR_USER>_*`. Turn on *Defer to production* under Advanced options to skip rebuilding
upstream models. Run `dbt deps` first with the `DBT_DEMO_DEPS_EAI` integration selected.

## Workshop map

| Module | Topic | Where to look | Lab guide |
|---|---|---|---|
| 1 | Foundations & environments | `env.yml`, `dbt_projects_profiles.yml`, `setup/01` | [01-foundations](docs/workshop/01-foundations.md) |
| 2 | Modeling best practices | `insurance_dbt/models`, `dbt_project.yml`, tests, contracts | [02-modeling](docs/workshop/02-modeling.md) |
| 3 | CI/CD | `.github/workflows`, `deploy/` | [03-cicd](docs/workshop/03-cicd.md) |
| 4 | Governance & security | `setup/00–02`, `grants` config, `runbooks/governance_checks.sql` | [04-governance](docs/workshop/04-governance.md) |
| 5 | Orchestration & operations | `setup/06_tasks.sql`, `runbooks/recover_failed_run.sql` | [05-orchestration](docs/workshop/05-orchestration.md) |
| + | Semantic view, agent, snapshots, project health, cost | `models/reporting`, `snapshots`, `analyses` | [06-extras](docs/workshop/06-extras.md) |

## Conventions

* Layers and prefixes: `stg_<source>__<entity>` (views, 1:1 with sources), `int_<domain>__<verb>`,
  `fct_` / `dim_` / `agg_` in marts, `rpt_` / `sem_` in reporting. These rules are enforced in CI by `dbt_project_evaluator`.
* Only `ref()` and `source()`: no hard-coded relations.
* Every model has a description and a primary-key test (unique + not_null, or a unique combination).
* Public models (`config.access: public`) have enforced contracts and fully documented columns.
* Incremental models merge on their key and filter on `_loaded_at`, so late-arriving rows are still processed.
* dbt version: **1.12.3** (latest dbt v1), pinned in the workflows.

## Cost notes

* Use a warehouse with `AUTO_SUSPEND = 60` and `AUTO_RESUME = TRUE`. Each run uses the calling
  session's warehouse through `CURRENT_WAREHOUSE()`, so it never wakes a second one.
* A full production build of all 100 models plus tests takes about 2–3 minutes on an adaptive or Small warehouse.
* Slim CI builds only changed models and their children. The task-graph roots are created
  **suspended**; resume them only if you want nightly runs.
* `analyses/cost_by_model.sql` breaks warehouse time down by model, layer and environment.

## Teardown

```bash
snow sql -f setup/99_teardown.sql
```
