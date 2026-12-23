-- Claim payments with claim context (incremental on ingestion time).
{{
    config(
        materialized='incremental',
        unique_key='claim_payment_id',
        incremental_strategy='merge',
        on_schema_change='append_new_columns'
    )
}}

with

payments as (

    select * from {{ ref('stg_claims__claim_payments') }}
    {{ incremental_loaded_at_filter() }}

),

claims as (

    select * from {{ ref('int_claims__enriched') }}

),

final as (

    select
        payments.claim_payment_id,
        payments.claim_id,
        claims.policy_id,
        claims.agency_id,
        claims.carrier_id,
        claims.lob_code,
        payments.payment_date,
        payments.payment_type,
        payments.payment_amount,
        payments._loaded_at
    from payments
    inner join claims
        on payments.claim_id = claims.claim_id

)

select * from final
