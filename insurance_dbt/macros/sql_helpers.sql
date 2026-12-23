{#- Small, reusable SQL helpers. Keep business logic in models; keep macros boring. -#}

{#- Carrier feeds send policy numbers with stray whitespace and mixed case. -#}
{% macro normalize_policy_number(column_name) -%}
    upper(trim({{ column_name }}))
{%- endmacro %}

{#- Division that returns null instead of failing on a zero denominator. -#}
{% macro safe_divide(numerator, denominator) -%}
    ({{ numerator }}) / nullif({{ denominator }}, 0)
{%- endmacro %}

{#- Money columns are always NUMBER(18,2). -#}
{% macro to_money(expression) -%}
    cast(round({{ expression }}, 2) as number(18, 2))
{%- endmacro %}

{#-
    Standard incremental filter on the ingestion timestamp. Using _loaded_at (not the business
    date) means late-arriving transactions are still picked up on the next run.
-#}
{% macro incremental_loaded_at_filter(column_name='_loaded_at') -%}
    {%- if is_incremental() %}
    where {{ column_name }} > (select coalesce(max({{ column_name }}), '1900-01-01'::timestamp_ltz) from {{ this }})
    {%- endif %}
{%- endmacro %}
