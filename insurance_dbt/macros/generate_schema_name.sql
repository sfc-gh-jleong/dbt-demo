{#-
    Environment-aware schema names (Workshop Modules 1 + 3).

      target prod  ->  <CUSTOM_SCHEMA>                    e.g. FINANCE
      any other    ->  <DBT_SCHEMA_PREFIX>_<CUSTOM_SCHEMA> e.g. DEV_JLEONG_FINANCE, PR_42_FINANCE

    DBT_SCHEMA_PREFIX comes from env.yml (dev: DEV_<user>, ci: overridden per PR via ENV_VARS).
    Every developer (in DBT_DEMO) and every pull request (in DBT_DEMO_CI, the `ci` target's database)
    gets an isolated copy of the project, while prod object grants stay in one place. Nodes without a
    custom schema use target.schema.
-#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- elif target.name == 'prod' -%}
        {{ custom_schema_name | trim | upper }}
    {%- else -%}
        {%- set prefix = env_var('DBT_SCHEMA_PREFIX', '') | trim | upper -%}
        {%- if prefix == '' -%}
            {{ exceptions.raise_compiler_error(
                "DBT_SCHEMA_PREFIX is not set for target '" ~ target.name ~ "'. Select an env.yml environment (dev/ci) "
                ~ "or pass ENV_VARS = ('DBT_SCHEMA_PREFIX' = '...')."
            ) }}
        {%- endif -%}
        {{ prefix }}_{{ custom_schema_name | trim | upper }}
    {%- endif -%}
{%- endmacro %}
