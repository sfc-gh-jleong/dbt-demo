-- Warehouse time by dbt model over the last 7 days, grouped by the JSON query tag that
-- macros/set_query_tag.sql attaches to every statement. Compile with `dbt compile -s cost_by_model`
-- and run the SQL in a worksheet (ACCOUNT_USAGE has up to ~45 minutes of latency).
select
    try_parse_json(query_tag):target::string as target,
    try_parse_json(query_tag):env_prefix::string as env_prefix,
    try_parse_json(query_tag):layer::string as layer,
    try_parse_json(query_tag):model::string as model,
    count(*) as query_count,
    round(sum(total_elapsed_time) / 1000, 1) as elapsed_seconds,
    round(sum(bytes_scanned) / power(1024, 3), 3) as gb_scanned
from snowflake.account_usage.query_history
where
    start_time >= dateadd(day, -7, current_timestamp())
    and try_parse_json(query_tag):app::string = 'dbt'
    and try_parse_json(query_tag):project::string = '{{ project_name }}'
group by 1, 2, 3, 4
order by elapsed_seconds desc
limit 25
