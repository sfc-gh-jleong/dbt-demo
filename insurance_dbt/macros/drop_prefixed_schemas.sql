{#-
    Housekeeping: drop every schema that starts with a prefix, e.g. a developer's sandbox.

        dbt run-operation drop_prefixed_schemas --args '{prefix: DEV_JLEONG, dry_run: true}'

    Refuses to touch prod schemas (prefix required, must start with DEV_ or PR_).
    CI uses the same logic in .github/workflows/pr_cleanup.yml.
-#}
{% macro drop_prefixed_schemas(prefix, dry_run=true) %}
    {%- set prefix = prefix | upper | trim -%}
    {%- if not (prefix.startswith('DEV_') or prefix.startswith('PR_')) -%}
        {{ exceptions.raise_compiler_error("Refusing to drop schemas for prefix '" ~ prefix ~ "': must start with DEV_ or PR_") }}
    {%- endif -%}

    {%- set schemas = run_query(
        "select schema_name from " ~ target.database ~ ".information_schema.schemata "
        ~ "where schema_name = '" ~ prefix ~ "' or startswith(schema_name, '" ~ prefix ~ "_')"
    ).columns[0].values() -%}

    {%- for schema in schemas -%}
        {%- if dry_run -%}
            {{ log("[dry run] would drop schema " ~ target.database ~ "." ~ schema, info=true) }}
        {%- else -%}
            {%- do run_query("drop schema if exists " ~ target.database ~ "." ~ schema ~ " cascade") -%}
            {{ log("dropped schema " ~ target.database ~ "." ~ schema, info=true) }}
        {%- endif -%}
    {%- endfor -%}
    {{ log(schemas | length ~ " schema(s) matched prefix " ~ prefix, info=true) }}
{% endmacro %}
