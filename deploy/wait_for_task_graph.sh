#!/usr/bin/env bash
# Waits for a task graph run that started at/after a given Snowflake timestamp and fails if the
# run failed. Used by pr_merged.yml after EXECUTE TASK.
#   bash deploy/wait_for_task_graph.sh <ROOT_TASK_NAME> "<snowflake timestamp>" [timeout_minutes]
set -euo pipefail

root_task="$1"
since="$2"
timeout_minutes="${3:-30}"

for ((i = 0; i < timeout_minutes * 2; i++)); do
  run=$(snow sql -x --format json -q "
    select state, first_error_task_name, first_error_message
    from table(DBT_DEMO.INFORMATION_SCHEMA.COMPLETE_TASK_GRAPHS(root_task_name => '${root_task}'))
    where schema_name = 'DBT_PROJECTS'
      and scheduled_time >= '${since}'::timestamp_ltz
    order by scheduled_time desc
    limit 1")
  state=$(echo "$run" | jq -r '.[0].STATE // empty')
  case "$state" in
    SUCCEEDED)
      echo "Task graph ${root_task} succeeded."
      exit 0
      ;;
    FAILED | CANCELLED)
      echo "::error::Task graph ${root_task} ${state} in $(echo "$run" | jq -r '.[0].FIRST_ERROR_TASK_NAME')"
      echo "$run" | jq -r '.[0].FIRST_ERROR_MESSAGE'
      echo "Recover with runbooks/recover_failed_run.sql"
      exit 1
      ;;
    *)
      echo "[$(date -u +%H:%M:%S)] waiting for ${root_task}..."
      sleep 30
      ;;
  esac
done

echo "::error::Timed out after ${timeout_minutes} minutes waiting for ${root_task}"
exit 1
