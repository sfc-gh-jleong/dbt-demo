-- What each producer earns on each commission line (incremental).
{{
    config(
        materialized='incremental',
        unique_key='statement_line_id',
        incremental_strategy='merge',
        on_schema_change='append_new_columns'
    )
}}

with

splits as (

    select * from {{ ref('int_commissions__producer_splits') }}
    {{ incremental_loaded_at_filter() }}

),

final as (

    select
        statement_line_id,
        statement_id,
        statement_period,
        statement_date,
        producer_id,
        producer_type,
        agency_id,
        carrier_id,
        policy_id,
        lob_code,
        commission_type_code,
        commission_split_pct,
        agency_commission_amount,
        producer_commission_amount,
        agency_retained_amount,
        _loaded_at
    from splits

)

select * from final
