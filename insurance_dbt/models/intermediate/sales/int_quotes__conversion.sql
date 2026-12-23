-- Quotes with the policy they bound into and time-to-bind.
with

quotes as (

    select * from {{ ref('stg_ams__quotes') }}

),

policies as (

    select * from {{ ref('stg_ams__policies') }}

),

final as (

    select
        quotes.quote_id,
        quotes.client_id,
        quotes.producer_id,
        quotes.carrier_id,
        quotes.lob_code,
        quotes.quote_date,
        date_trunc('month', quotes.quote_date)::date as quote_month,
        quotes.quote_status,
        quotes.is_bound,
        quotes.quoted_premium,
        quotes.bound_policy_id,
        policies.written_premium as bound_written_premium,
        policies.effective_date as bound_effective_date,
        datediff(day, quotes.quote_date, policies.effective_date) as days_to_bind
    from quotes
    left join policies
        on quotes.bound_policy_id = policies.policy_id

)

select * from final
