#!/usr/bin/env bash
# One-shot account setup for the dbt Projects on Snowflake SDLC demo.
#
#   GITHUB_REPO=<owner>/<repo> WAREHOUSE=COMPUTE_WH ./setup/bootstrap.sh [snow connection name]
#
# Needs a Snowflake user that can use ACCOUNTADMIN (roles, users, integrations) and the GitHub
# CLI (to look up the repository's numeric ids for the OIDC subject). Every script is idempotent.
set -euo pipefail
cd "$(dirname "$0")"

: "${GITHUB_REPO:?set GITHUB_REPO=<owner>/<repo>}"
WAREHOUSE="${WAREHOUSE:-COMPUTE_WH}"
CONN=()
if [ $# -ge 1 ]; then CONN=(--connection "$1"); fi

owner="${GITHUB_REPO%%/*}"
repo="${GITHUB_REPO##*/}"
read -r owner_id repo_id < <(gh api "repos/${GITHUB_REPO}" --jq '"\(.owner.id) \(.id)"')
admin_user=$(snow sql "${CONN[@]}" --format json -q "select current_user() as u" | jq -r '.[0].U')

run() { echo "==> $1"; snow sql "${CONN[@]}" --role ACCOUNTADMIN -f "$@" > /dev/null; }

run 00_roles_and_warehouse.sql -D "warehouse=${WAREHOUSE}" -D "admin_user=${admin_user}"
run 01_database_and_schemas.sql
run 02_service_users.sql -D "warehouse=${WAREHOUSE}" \
  -D "github_owner=${owner}" -D "github_owner_id=${owner_id}" \
  -D "github_repo=${repo}" -D "github_repo_id=${repo_id}"
run 03_external_access.sql
run 04_raw_data_generator.sql -D "warehouse=${WAREHOUSE}"
run 05_simulate_new_day.sql
run 06_tasks.sql -D "warehouse=${WAREHOUSE}"

cat <<MSG

Snowflake is ready. Next:
  1. In GitHub (${GITHUB_REPO}): create environments 'ci' and 'prod' (add a required reviewer on prod),
     and repository variables SNOWFLAKE_ACCOUNT=<org>-<account> and SNOWFLAKE_WAREHOUSE=${WAREHOUSE}.
  2. Push to main: the CD workflow deploys DBT_DEMO.DBT_PROJECTS.INSURANCE_DBT and runs the task graph.
  3. Then: snow sql -f setup/07_intelligence_agent.sql -D warehouse=${WAREHOUSE}
MSG
