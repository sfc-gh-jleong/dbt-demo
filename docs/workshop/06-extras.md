# Optional topics built into the repo

## Semantic views from dbt + Snowflake Intelligence (≈20 min)

* [`models/reporting/sem_agency_commissions.sql`](../../insurance_dbt/models/reporting/sem_agency_commissions.sql)
  is a dbt model (`materialized='semantic_view'`, package `Snowflake-Labs/dbt_semantic_view`). It has
  6 logical tables built on the public marts, plus relationships, dimensions with synonyms, metrics
  (including a derived effective commission rate), AI instructions and two verified queries.
* Because it's a model, it's versioned, reviewed in PRs, built by CI and deployed by CD like everything else.
  Descriptions and synonyms live in the SQL body, because YAML descriptions don't reach semantic views.
* `setup/07_intelligence_agent.sql` creates **Agency Commissions Analyst**
  (`DBT_DEMO.AGENTS.AGENCY_COMMISSIONS_ANALYST`), a Cortex Agent with a Cortex Analyst tool over the semantic view.
  It's registered as an `exposure` (`agency_commissions_agent`), so `dbt ls --select +exposure:agency_commissions_agent`
  shows everything the agent depends on.
* Try: *"What was total commission revenue by carrier last year?"*, *"Which 10 agencies wrote the most premium
  in the last 12 months?"*, *"How has our effective commission rate trended by month this year?"*
* Governance: Cortex Analyst checks SELECT on the semantic view **and** on the underlying marts.

## Snapshots & SCD Type 2 (≈15 min)

* Defined in YAML (`snapshots/snapshots.yml`): timestamp strategy on `updated_at`, snapshotting the staging
  views, `dbt_valid_to_current` = `9999-12-31`.
* `simulate_new_day()` expires and cancels policies, moves producers between branches and edits commission
  rates in place, so every `dbt build` captures new history:
  ```sql
  SELECT schedule_id, commission_rate, dbt_valid_from, dbt_valid_to
  FROM DBT_DEMO.SNAPSHOTS.SNP_CARRIER__COMMISSION_SCHEDULES
  QUALIFY COUNT(*) OVER (PARTITION BY schedule_id) > 1 ORDER BY schedule_id, dbt_valid_from;
  ```
* In CI, snapshots behave like any other node: they only build when changed (`state:modified+`), and only into `DBT_DEMO_CI.PR_<n>_SNAPSHOTS`.

## Project health with dbt_project_evaluator (≈15 min)

* Configured through `vars` in `dbt_project.yml`: our layers, prefixes (`stg_`, `int_`, `fct_`/`dim_`/`agg_`,
  `rpt_`/`sem_`) and an exclusion for the semantic view.
* In CI it runs with `--warn-error`, so any violation fails the PR: naming, model fanout, rejoining of
  upstream concepts, missing PK tests, undocumented models, public models without contracts, sources without freshness, and so on.
* In prod it builds into `DBT_DEMO.PROJECT_HEALTH`, a queryable record of project health over time.
* Try it: rename `rpt_executive_kpis` to `executive_kpis` in a branch and watch `fct_model_naming_conventions` fail CI.

## Cost attribution & observability (≈15 min)

* `macros/set_query_tag.sql` tags every statement with `{"app":"dbt","target","env_prefix","layer","model",...}`.
* `analyses/cost_by_model.sql` ranks models by elapsed time and GB scanned, split by `prod` / `PR_<n>` / `DEV_<user>`.

## Not built (good follow-up sessions)

* **Masking and row access policies via tags:** tag PII columns in staging, attach tag-based masking, and
  add a row access policy that limits producers to their own agency.
* **Dynamic tables:** for example `dt_open_claims_monitor` with a `target_lag`, compared with incremental.
* **Alerting:** task error notifications and a Snowflake Alert on failed rows in `DBT_PROJECT_EXECUTION_HISTORY`.
* **dbt v2 readiness** and **multi-project / data mesh** (groups and public models are already in place).
