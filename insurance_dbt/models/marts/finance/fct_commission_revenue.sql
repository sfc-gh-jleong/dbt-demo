-- Commission revenue: one row per carrier statement line (public, contracted, incremental).
-- New statement lines arrive daily; merging on statement_line_id only processes what's new.
{{
    config(
        materialized='incremental',
        unique_key='statement_line_id',
        incremental_strategy='merge',
        on_schema_change='append_new_columns'
    )
}}

with

lines as (

    select * from {{ ref('int_commission_lines__matched_to_policy') }}
    {{ incremental_loaded_at_filter() }}

),

final as (

    select
        statement_line_id::int as statement_line_id,
        statement_id::int as statement_id,
        statement_reference::varchar as statement_reference,
        statement_period::date as statement_period,
        statement_date::date as statement_date,
        carrier_id::int as carrier_id,
        agency_id::int as agency_id,
        policy_id::int as policy_id,
        policy_number::varchar as policy_number,
        producer_id::int as producer_id,
        lob_code::varchar as lob_code,
        commission_type_code::varchar as commission_type_code,
        transaction_id::int as transaction_id,
        {{ to_money('written_premium') }} as written_premium,
        commission_rate::number(6, 4) as commission_rate,
        {{ to_money('commission_amount') }} as commission_amount,
        currency_code::varchar as currency_code,
        match_status::varchar as match_status,
        _loaded_at::timestamp_ltz as _loaded_at
    from lines

)

select * from final
