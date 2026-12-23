{% docs __overview__ %}
# Insurance agency network — dbt Projects on Snowflake

A network of 50 independent agencies places business with 25 carriers. Carriers pay the agencies
commission on every premium transaction; the agencies split it with their producers and reconcile
what they were paid against what their contracts say they should have been paid.

| Layer | Folder | Materialization | Models |
|---|---|---|---|
| Staging | `models/staging/<source>` | view | 35 — one per source table, rename + cast only |
| Intermediate | `models/intermediate/<domain>` | view / ephemeral / table | 28 — business logic building blocks |
| Marts | `models/marts/<domain>` | table / incremental | 31 — facts, dimensions, aggregates |
| Reporting | `models/reporting` | table / semantic view | 6 — dashboard-ready + semantic view |

**Public models** (contracts enforced) are the governed interface for dashboards and other teams:
`dim_date`, `dim_agency`, `dim_carrier`, `dim_producer`, `dim_line_of_business`, `fct_written_premium`,
`fct_commission_revenue`, `fct_commission_reconciliation` and the five `rpt_` models.

Source systems: Agency Management System (AMS), carrier downloads + commission statements, claims,
billing, CRM, HR/licensing, reference data. Data is synthetic (see `setup/04_raw_data_generator.sql`).
{% enddocs %}
