-- Policy transactions with policy attributes (incremental on ingestion time).
{{
    config(
        materialized='incremental',
        unique_key='transaction_id',
        incremental_strategy='merge',
        on_schema_change='append_new_columns'
    )
}}

with

transactions as (

    select * from {{ ref('int_policy_transactions__signed_premium') }}
    {{ incremental_loaded_at_filter() }}

),

final as (

    select
        transaction_id,
        policy_id,
        policy_number,
        transaction_type,
        commission_type_code,
        business_type,
        transaction_date,
        transaction_month,
        transaction_effective_date,
        client_id,
        producer_id,
        branch_id,
        agency_id,
        carrier_id,
        product_id,
        lob_code,
        lob_category,
        state_code,
        written_premium,
        is_inception,
        _loaded_at
    from transactions

)

select * from final
