# Workshop lab guides

These guides follow the agenda for *The dbt Software Development Lifecycle on Snowflake*. Each one has
the concepts to talk through, the files to open, and hands-on steps with the expected result.

| Time | Module | Guide |
|---|---|---|
| 12:00 | Lunch · pilot goals | [00-kickoff](00-kickoff.md) |
| 1:00 | 1 · Foundations & environment setup (25 min) | [01-foundations](01-foundations.md) |
| 1:25 | 2 · Modeling best practices (50 min) | [02-modeling](02-modeling.md) |
| 2:15 | 3 · CI/CD (45 min) | [03-cicd](03-cicd.md) |
| 3:10 | 4 · Governance & security (35 min) | [04-governance](04-governance.md) |
| 3:45 | 5 · Orchestration & operations (35 min) | [05-orchestration](05-orchestration.md) |
| 4:20 | Demo · repair agent (Private Preview) | [05-orchestration § Demo](05-orchestration.md#demo-dbt-projects-repair-agent-private-preview) |
| + | Optional topics | [06-extras](06-extras.md) |

## Before the session (presenter checklist)

- [ ] `setup/bootstrap.sh` has run in the pilot account and the first CD run is green.
- [ ] `setup/07_intelligence_agent.sql` has run.
- [ ] Each attendee has a Snowflake user with `DBT_DEMO_DEVELOPER` (and, for the governance lab, `DBT_DEMO_OBSERVER` / an analyst role).
- [ ] Each attendee has a Snowsight Workspace connected to the repo (or a fork).
- [ ] `exercise/*` branches exist on the remote (`git branch -r`).
- [ ] For persona demos in worksheets: `USE SECONDARY ROLES NONE;` (see Module 4).
- [ ] Optional: resume `T_SIMULATE_INGEST` and `T_INSURANCE_DBT_ROOT` the day before so there is fresh history.

## The story

A network of independent agencies sells personal and commercial insurance through 25 carriers.
Every month each carrier sends each agency a **commission statement**. The agency's accounting team
has to answer three questions, and this project answers them:

1. Were we paid what our contracts say? (`fct_commission_reconciliation`, `rpt_commission_variance`)
2. What do we owe each producer and manager? (`fct_producer_commission_payouts`, `fct_override_commissions`)
3. How is the book of business doing? (`rpt_agency_performance`, `rpt_executive_kpis`, `agg_loss_ratio`)

The data contains realistic problems: duplicate clients from a legacy migration, carriers paying the
wrong rate, messy policy numbers on statements, transactions missing from statements, lapsed
producer licenses, and late-arriving transactions.
