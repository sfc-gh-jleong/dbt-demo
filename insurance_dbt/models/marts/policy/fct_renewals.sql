-- Policy terms that have reached (or are within 60 days of) expiration and their renewal outcome.
with

renewals as (

    select * from {{ ref('int_policies__renewal_chain') }}

),

final as (

    select
        policy_id,
        policy_number,
        policy_family_number,
        term_number,
        next_policy_id,
        agency_id,
        producer_id,
        carrier_id,
        lob_code,
        client_id,
        expiration_date,
        expiration_month,
        written_premium,
        next_written_premium,
        renewal_outcome,
        is_renewed,
        renewal_premium_change_pct,
        tenure_months
    from renewals
    where expiration_date <= dateadd(day, 60, current_date())

)

select * from final
