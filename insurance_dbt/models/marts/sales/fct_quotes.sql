-- One row per quote with bind outcome.
with

quotes as (

    select * from {{ ref('int_quotes__conversion') }}

),

final as (

    select
        quote_id,
        client_id,
        producer_id,
        carrier_id,
        lob_code,
        quote_date,
        quote_month,
        quote_status,
        is_bound,
        quoted_premium,
        bound_policy_id,
        bound_written_premium,
        days_to_bind
    from quotes

)

select * from final
