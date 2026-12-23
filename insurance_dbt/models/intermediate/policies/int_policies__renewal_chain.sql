-- Links each policy term to the next one in its family and classifies the renewal outcome.
with

policies as (

    select * from {{ ref('int_policies__enriched') }}

),

chained as (

    select
        policy_id,
        policy_number,
        policy_family_number,
        term_number,
        prior_policy_id,
        agency_id,
        producer_id,
        carrier_id,
        lob_code,
        client_id,
        effective_date,
        expiration_date,
        written_premium,
        policy_status,
        lead(policy_id) over (partition by policy_family_number order by term_number) as next_policy_id,
        lead(written_premium) over (partition by policy_family_number order by term_number) as next_written_premium,
        first_value(effective_date) over (partition by policy_family_number order by term_number) as original_effective_date,
        count(*) over (partition by policy_family_number) as terms_in_family
    from policies

),

final as (

    select
        policy_id,
        policy_number,
        policy_family_number,
        term_number,
        prior_policy_id,
        next_policy_id,
        agency_id,
        producer_id,
        carrier_id,
        lob_code,
        client_id,
        effective_date,
        expiration_date,
        date_trunc('month', expiration_date)::date as expiration_month,
        written_premium,
        next_written_premium,
        policy_status,
        original_effective_date,
        terms_in_family,
        next_policy_id is not null as is_renewed,
        case
            when policy_status = 'Cancelled' then 'Cancelled'
            when next_policy_id is not null then 'Renewed'
            when expiration_date > current_date() then 'Pending'
            else 'Lapsed'
        end as renewal_outcome,
        {{ safe_divide('next_written_premium - written_premium', 'written_premium') }} as renewal_premium_change_pct,
        datediff(month, original_effective_date, expiration_date) as tenure_months
    from chained

)

select * from final
