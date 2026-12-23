# Module 1 · Foundations & environment setup (25 min)

## Concepts

* **Workspaces**: the browser IDE, connected to Git, where developers author and run dbt.
* **dbt project object**: a deployed project that Snowflake executes with `EXECUTE DBT PROJECT`. Ours is
  `DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT`. It has a single mutable **live version**, and
  `ALTER DBT PROJECT … DEPLOY FROM` (or `snow dbt deploy`) replaces it while keeping run history.
* **dbt version**: pinned to **1.12.3**, the latest dbt v1, for the broadest package and materialization support.
* **No infrastructure**: no Python environment, no Airflow cluster, no CLI version drift on laptops.

## Files to open

| File | What to point out |
|---|---|
| [`insurance_dbt/dbt_projects_profiles.yml`](../../insurance_dbt/dbt_projects_profiles.yml) | Three targets, no credentials. `dev` uses *your* role; `ci` and `prod` pin a role. Read only by Snowflake, so it never clobbers a local `~/.dbt/profiles.yml`. |
| [`insurance_dbt/env.yml`](../../insurance_dbt/env.yml) | One Git-versioned file replaces per-machine `.env` files. Values are SQL (`CURRENT_USER()`, `CURRENT_WAREHOUSE()`) resolved **before** dbt starts. |
| [`insurance_dbt/macros/generate_schema_name.sql`](../../insurance_dbt/macros/generate_schema_name.sql) | `DEV_<USER>_FINANCE` / `PR_42_FINANCE` / `FINANCE`: isolation without extra databases. |
| [`setup/01_database_and_schemas.sql`](../../setup/01_database_and_schemas.sql) | One database, one schema per layer/domain, platform schemas for the project objects. |

Environment value resolution order: `ENV_VARS` on the run → shell variables (Snowflake CLI) → the selected environment in `env.yml`.

## Hands-on

1. **Connect a workspace to the repo.** In Snowsight, go to *Projects → Workspaces → Create → From Git repository*.
   Use your fork's URL and a personal access token or OAuth, then open the `insurance_dbt` folder.
2. **Install packages.** Select profile target `dev` and environment `dev`. Run `dbt deps`, choosing the
   external access integration `DBT_DEMO_DEPS_EAI`.
3. **Build staging into your sandbox:**
   ```
   dbt build --select staging
   ```
   *Expected:* 35 views in `DBT_DEMO.DEV_<YOUR_USER>_STAGING` and about 240 passing tests.
4. **Confirm where it landed:**
   ```sql
   SHOW VIEWS IN SCHEMA DBT_DEMO.DEV_<YOUR_USER>_STAGING;
   ```
5. **Look at the production object.** Go to *Transformation → dbt Projects → INSURANCE_DBT*. Point out
   its runs, the dbt version, the default target and environment (`prod` / `prod`), and auto-compile off.
   ```sql
   SHOW DBT PROJECTS IN SCHEMA DBT_DEMO.DBT_PROJECTS;
   ```

> **Discussion:** "Where does `role:` come from in each target?" In `dev` it's `env_var('DBT_CURRENT_ROLE')`,
> which resolves to `CURRENT_ROLE()` of whoever is running it. That's the agenda tip for collapsing the
> two-role model to one role in development.
