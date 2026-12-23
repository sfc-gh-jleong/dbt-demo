# Kickoff · pilot goals (12:00, over lunch)

Use the discovery questions from the agenda to anchor the pilot. Map each answer to this repo so the
afternoon builds on something concrete.

| Discovery question | Where it shows up in this repo |
|---|---|
| Which domain is in scope, who consumes it? | `models/marts/<domain>`, `exposures.yml` (dashboards + agent), groups in `models/_groups.yml` |
| Biggest pain points (speed, quality, cost, visibility)? | Slim CI (`incoming_pr.yml`), tests + contracts, `analyses/cost_by_model.sql`, MONITOR access |
| Freshness SLAs, run frequency? | `freshness:` in `models/staging/*/_*__sources.yml`, task schedule in `setup/06_tasks.sql` |
| Who owns prod, who approves changes? | `prod` GitHub environment reviewers, `DBT_DEMO_DEPLOYER` vs `DBT_DEMO_TRANSFORMER` |

## Pilot success criteria (draft) → how this repo demonstrates each

| Criterion | Demonstrated by |
|---|---|
| Pilot project deployed as a dbt project object | `DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT`, deployed by `pr_merged.yml` |
| PRs gated by automated CI checks | `incoming_pr.yml` + branch protection on `main` |
| Prod runs scheduled via Tasks under a service account | `setup/06_tasks.sql` (owned by `DBT_DEMO_TRANSFORMER`, not a person) |
| Failures visible and recoverable without a full rerun | MONITOR grants + `runbooks/recover_failed_run.sql` (`result:error+`) |
