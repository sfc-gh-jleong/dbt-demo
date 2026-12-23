# Module 2 · Modeling best practices (50 min)

## The DAG

```
sources (RAW_*, freshness) ─► staging (35 views) ─► intermediate (28) ─► marts (31) ─► reporting (6)
```

| Layer | Rules in this repo | Example |
|---|---|---|
| **Staging** | 1:1 with a source table, rename + cast + light normalization, always a view, one folder per source. | `stg_carrier__commission_statement_lines`: normalizes policy numbers and currency codes. |
| **Intermediate** | Business logic building blocks, grouped by domain. Views by default; heavy nodes opt into `table`, small ones into `ephemeral`. | `int_commissions__reconciled`: expected vs received commission. |
| **Marts** | Facts (`fct_`), dimensions (`dim_`), aggregates (`agg_`) per domain schema. Tables, or incremental for large, growing facts. | `fct_commission_revenue` (incremental merge). |
| **Reporting** | Dashboard-ready tables plus a semantic view for AI. | `rpt_commission_variance`, `sem_agency_commissions`. |

Folder-level configs live in [`dbt_project.yml`](../../insurance_dbt/dbt_project.yml): schema,
materialization, tags (`layer:*`, `domain:*`), groups and grants. Individual models only override
what's different, for example `{{ config(materialized='table') }}` on `int_policies__enriched`.

## Materializations used

| Materialization | Models | Why |
|---|---|---|
| view | all staging, most intermediate | Cheap, always current, and incremental filters push down to raw. |
| ephemeral | `int_policies__term_status` | Tiny helper inlined as a CTE; no object created. |
| table | `int_policies__enriched`, `int_commissions__*`, most marts | Re-used or heavy; also keeps view chains short. |
| incremental (merge) | `fct_commission_revenue`, `fct_policy_transactions`, `fct_payments`, `fct_claim_payments`, `fct_producer_commission_payouts` | Large, append-mostly facts. Filters on `_loaded_at` (see `macros/sql_helpers.sql`), so late-arriving rows are picked up. |
| semantic_view | `sem_agency_commissions` | Cortex Analyst / Snowflake Intelligence (see [06-extras](06-extras.md)). |
| snapshot (SCD2) | `snp_ams__policies`, `snp_ams__producers`, `snp_carrier__commission_schedules` | History of in-place changes. |

`threads: 8` in every target.

## Quality & documentation

* **Primary-key tests on every model**: `unique` + `not_null`, or `dbt_utils.unique_combination_of_columns`.
* **Relationships** across staging foreign keys, and from marts to their dimensions.
* **Accepted values** on status and type columns; `dbt_expectations` ranges on rates and ratios.
* **Warn vs error**: `fct_commission_revenue.commission_rate` between 0 and 1 is `severity: warn`.
  A carrier sending a negative rate is worth flagging but shouldn't stop the pipeline.
* **Unit tests** for the logic that pays people (`models/intermediate/commissions/_commissions__models.yml`):
  the producer split math, reconciliation status rules, and the client de-duplication rule.
* **Singular tests** (`tests/`): the reconciliation ties to revenue, splits sum to agency commission,
  and policy terms don't overlap.
* **Contracts** on the 13 public models: column names and types are enforced at build time.
* **Descriptions** on every model, plus every column of public models. `persist_docs` pushes them
  into Snowflake comments, so they show up in Snowsight and Horizon.
* **Project health**: `dbt_project_evaluator` checks naming, DAG shape, test and docs coverage, and
  contracts on public models. It runs as a CI gate (Module 3).

## Cost-aware development

* **Defer to production** in Workspaces (*Advanced options*), so you don't rebuild upstream models.
* **Selectors** instead of the whole DAG: `dbt build --select +fct_commission_reconciliation` or
  `dbt build --selector finance` (see `selectors.yml`).
* Incremental models: run `simulate_new_day()` and rebuild; only the new rows are merged.

## Hands-on

1. **Walk one pipeline end to end:** carrier statement line → `stg_carrier__commission_statement_lines` →
   `int_commission_lines__normalized` → `int_commission_lines__matched_to_policy` →
   `int_commissions__reconciled` → `fct_commission_reconciliation` → `rpt_commission_variance`.
   ```sql
   SELECT reconciliation_status, COUNT(*), SUM(commission_variance)
   FROM DBT_DEMO.FINANCE.FCT_COMMISSION_RECONCILIATION GROUP BY 1 ORDER BY 2 DESC;
   ```
2. **Build a slice with defer.** In your workspace, enable *Defer to production* and run
   `dbt build --select fct_commission_reconciliation+`. *Expected:* only 4–6 nodes build; upstream refs
   resolve to prod `INTERMEDIATE.*`.
3. **See an incremental run do less.**
   ```sql
   CALL DBT_DEMO.DBT_PROJECTS.SIMULATE_NEW_DAY();
   ```
   Then run `dbt run --select fct_commission_revenue` twice. In the logs, the first run merges the new
   lines; the second merges zero rows.
4. **Break a unit test on purpose.** In `int_commissions__producer_splits.sql`, change
   `commission_split_pct` to `(1 - commission_split_pct)` and run `dbt test --select int_commissions__producer_splits`.
   The unit test fails before any data is touched. Revert the change (you'll do this again in a PR in Module 3).
5. **Generate docs:** run `dbt docs generate`, then look at model and column comments on
   `DBT_DEMO.FINANCE.FCT_COMMISSION_REVENUE` in Snowsight.
