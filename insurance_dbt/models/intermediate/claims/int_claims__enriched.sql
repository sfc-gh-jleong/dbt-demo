-- Claims with policy context, adjuster, paid-to-date and outstanding reserve (incurred = paid + reserve).
with

claims as (

    select * from {{ ref('stg_claims__claims') }}

),

policies as (

    select * from {{ ref('int_policies__enriched') }}

),

adjusters as (

    select * from {{ ref('stg_claims__adjusters') }}

),

payments as (

    select * from {{ ref('int_claims__payments_summarized') }}

),

reserves as (

    select * from {{ ref('int_claims__latest_reserve') }}

),

joined as (

    select
        claims.claim_id,
        claims.claim_number,
        claims.policy_id,
        policies.policy_number,
        policies.client_id,
        policies.agency_id,
        policies.producer_id,
        policies.carrier_id,
        policies.lob_code,
        policies.lob_category,
        policies.state_code,
        claims.loss_date,
        claims.reported_date,
        claims.report_lag_days,
        claims.loss_cause,
        claims.claim_status,
        claims.closed_date,
        datediff(day, claims.reported_date, coalesce(claims.closed_date, current_date())) as days_open,
        claims.adjuster_id,
        adjusters.adjuster_name,
        coalesce(payments.indemnity_paid_amount, 0) as indemnity_paid_amount,
        coalesce(payments.expense_paid_amount, 0) as expense_paid_amount,
        coalesce(payments.total_paid_amount, 0) as total_paid_amount,
        coalesce(payments.payment_count, 0) as payment_count,
        iff(claims.claim_status = 'Closed', 0, coalesce(reserves.outstanding_reserve_amount, 0)) as outstanding_reserve_amount,
        reserves.initial_reserve_amount,
        claims._loaded_at
    from claims
    inner join policies
        on claims.policy_id = policies.policy_id
    left join adjusters
        on claims.adjuster_id = adjusters.adjuster_id
    left join payments
        on claims.claim_id = payments.claim_id
    left join reserves
        on claims.claim_id = reserves.claim_id

),

final as (

    select
        *,
        total_paid_amount + outstanding_reserve_amount as incurred_loss_amount
    from joined

)

select * from final
