{#-
    Cost attribution (optional agenda topic "Cost attribution & observability").

    Every statement dbt runs for a node is tagged with a JSON query tag, so warehouse cost can be
    grouped by environment, layer and model straight from QUERY_HISTORY:

        select try_parse_json(query_tag):model::string as model, sum(execution_time) / 1000 as seconds
        from snowflake.account_usage.query_history
        where try_parse_json(query_tag):app::string = 'dbt' ...

    Overrides dbt-snowflake's set_query_tag(); dbt resets the original tag after each node.
    See analyses/cost_by_model.sql.
-#}
{% macro set_query_tag() -%}
    {%- if model is not defined or model is none -%}
        {{ return(none) }}
    {%- endif -%}
    {%- set tag = {
        "app": "dbt",
        "project": project_name,
        "target": target.name,
        "env_prefix": env_var('DBT_SCHEMA_PREFIX', 'PROD') if target.name != 'prod' else 'PROD',
        "resource_type": model.resource_type,
        "layer": (model.fqn[1] if model.fqn | length > 2 else 'root'),
        "model": model.name,
        "invocation_id": invocation_id,
    } -%}
    {%- set original_query_tag = get_current_query_tag() -%}
    {%- do run_query("alter session set query_tag = '" ~ (tojson(tag) | replace("'", "")) ~ "'") -%}
    {{ return(original_query_tag) }}
{%- endmacro %}
