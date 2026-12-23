-- One row per policy term: attributes, renewal outcome, in-force status and coverage summary.
with

policies as (

    select * from {{ ref('int_policies__enriched') }}

),

renewals as (

    select * from {{ ref('int_policies__renewal_chain') }}

),

term_status as (

    select * from {{ ref('int_policies__term_status') }}

),

coverages as (

    select * from {{ ref('int_coverages__pivoted_by_policy') }}

),

final as (

    select
        policies.policy_id,
        policies.policy_number,
        policies.policy_family_number,
        policies.term_number,
        policies.business_type,
        policies.client_id,
        policies.producer_id,
        policies.agency_id,
        policies.carrier_id,
        policies.product_id,
        policies.product_name,
        policies.lob_code,
        policies.lob_name,
        policies.lob_category,
        policies.state_code,
        policies.effective_date,
        policies.expiration_date,
        policies.term_months,
        policies.written_premium,
        policies.policy_status,
        policies.cancel_date,
        policies.payment_plan_code,
        renewals.renewal_outcome,
        renewals.next_policy_id,
        renewals.original_effective_date,
        renewals.tenure_months,
        term_status.is_in_force,
        term_status.days_to_expiration,
        term_status.is_expiring_soon,
        coalesce(coverages.coverage_count, 0) as coverage_count,
        coverages.total_limit_amount,
        coverages.max_deductible_amount,
        coverages.coverage_codes
    from policies
    left join renewals
        on policies.policy_id = renewals.policy_id
    left join term_status
        on policies.policy_id = term_status.policy_id
    left join coverages
        on policies.policy_id = coverages.policy_id

)

select * from final
