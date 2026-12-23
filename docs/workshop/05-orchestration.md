# Module 5 · Orchestration & operations (35 min)

## The production task graph

```
T_SIMULATE_INGEST      05:30 UTC  CALL SIMULATE_NEW_DAY()        (stands in for your ingestion tool)

T_INSURANCE_DBT_ROOT   06:00 UTC  EXECUTE DBT PROJECT … 'source freshness --target prod'
  └─ T_INSURANCE_DBT_BUILD        EXECUTE DBT PROJECT … 'build --target prod'
       └─ T_INSURANCE_DBT_DOCS    EXECUTE DBT PROJECT … 'docs generate --target prod'
```

Defined in [`setup/06_tasks.sql`](../../setup/06_tasks.sql):

* Tasks live in **the same schema as the project object** (`DBT_DEMO.DBT_PROJECTS`).
* **Owned by `DBT_DEMO_TRANSFORMER`**, a role rather than a person, so scheduling keeps working when people leave.
* **Same warehouse** in the task and the profile (`env.yml` → `CURRENT_WAREHOUSE()`).
* **Freshness gates the build.** Transactional sources `warn_after: 1 day` and `error_after: 7 days`, so a
  stale feed fails the root and the build is skipped.
* **Sequential graph on one object**, so the default writeback is fine. Sibling tasks running the same object
  in parallel would need `WRITEBACK = FALSE`.
* **Roots are created suspended.** CD runs the graph after each deploy with `EXECUTE TASK`; resume the roots
  for nightly runs.

### Tasks vs Astronomer (Airflow)

Use **Tasks** for Snowflake-only pipelines (no extra infrastructure; CRON, `AFTER` and stream triggers). Use
**Airflow** when dbt is one step in a cross-system flow. Airflow's only job is to call `EXECUTE DBT PROJECT`
at the right time; dbt still runs inside Snowflake:

```python
from airflow.providers.common.sql.operators.sql import SQLExecuteQueryOperator

dbt_build = SQLExecuteQueryOperator(
    task_id="dbt_build",
    conn_id="snowflake_prod",           # key-pair service user whose role is DBT_DEMO_TRANSFORMER
    sql="EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT "
        "ARGS = 'build --target prod' ENVIRONMENT = 'prod'",
)
```

Pick **one owner per schedule** (Tasks *or* Airflow) to avoid overlapping runs. Run history, lineage and
artifacts look the same in Snowsight either way.

## Monitor & recover

* Snowsight: *Transformation → dbt Projects → INSURANCE_DBT → Runs*, and *Monitoring → Task History*.
* SQL: `DBT_DEMO.INFORMATION_SCHEMA.DBT_PROJECT_EXECUTION_HISTORY()` and `SYSTEM$GET_DBT_LOG('<query_id>')`.
* **Rerun only what failed** with [`runbooks/recover_failed_run.sql`](../../runbooks/recover_failed_run.sql):
  * errors: `--select result:error+` with `IMPORTS = (SYSTEM$DBT_GET_LAST_FAILED_RUN_TARGET(...) AS 'state')`
  * failed **tests**: rerun the tested model and its children (`--select <model>+`). `result:fail+` doesn't
    reach downstream models, because tests have no children.
  * by query id: `SYSTEM$LOCATE_DBT_ARTIFACTS('<query_id>')` mounted at `./imports/state/target`

## Cost controls

* `AUTO_SUSPEND = 60`, `AUTO_RESUME = TRUE` on the dbt warehouse; size it to match `threads: 8`.
* Incremental models plus Slim CI cut work that doesn't need to rerun.
* [`analyses/cost_by_model.sql`](../../analyses/cost_by_model.sql): warehouse time by model, layer and environment,
  using the JSON query tags from `macros/set_query_tag.sql`.

## Hands-on

1. **Run the graph:** `EXECUTE TASK DBT_DEMO.DBT_PROJECTS.T_INSURANCE_DBT_ROOT;` (as the deployer or transformer),
   then watch it in *Task History*.
2. **Force a failure (a carrier sends a bad currency code):**
   ```sql
   CALL DBT_DEMO.DBT_PROJECTS.SIMULATE_NEW_DAY(TRUE);   -- one carrier's lines arrive with currency 'US$'
   EXECUTE TASK DBT_DEMO.DBT_PROJECTS.T_INSURANCE_DBT_ROOT;
   ```
   *Expected:* `T_INSURANCE_DBT_BUILD` fails. The `accepted_values` test on
   `stg_carrier__commission_statement_lines.currency_code` fails, and its downstream models
   (reconciliation, revenue, payouts) are **skipped**, so bad data never reaches the marts.
3. **Diagnose** as `DBT_DEMO_OBSERVER` (MONITOR only): find the failed query id in execution history and read
   `SYSTEM$GET_DBT_LOG`.
4. **Recover, option A (data fix + targeted rerun).** The carrier resends the lines:
   ```sql
   USE ROLE DBT_DEMO_ADMIN;
   UPDATE DBT_DEMO.RAW_CARRIER.COMMISSION_STATEMENT_LINES SET currency_code = 'USD' WHERE currency_code = 'US$';
   USE ROLE DBT_DEMO_TRANSFORMER;
   EXECUTE DBT PROJECT DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT
     ARGS = 'build --target prod --select stg_carrier__commission_statement_lines+' ENVIRONMENT = 'prod';
   ```
   Only the affected branch of the DAG rebuilds, not all 100 models.
5. **Recover, option B (code fix through the SDLC).** Open a PR from `exercise/fix-currency-mapping`, which maps
   `US$` to `USD` in staging and adds a unit test. Slim CI builds the staging model and everything downstream;
   merge, and CD redeploys and reruns.
6. **Compare in Snowsight:** a run started by the task looks the same as a run started from Airflow or SQL.

## Demo · dbt Projects repair agent (Private Preview)

Start from the failure in step 2. First show the manual path (Query History → dbt log → `result:error+`), then
let the repair agent investigate the same failed run and propose a fix. It builds on what's already set up
here: artifacts, MONITOR access, and the CI/CD review gate for the proposed change.
