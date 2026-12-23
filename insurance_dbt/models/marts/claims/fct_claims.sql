-- One row per claim with paid, reserved and incurred amounts.
with

claims as (

    select * from {{ ref('int_claims__enriched') }}

),

final as (

    select
        claim_id,
        claim_number,
        policy_id,
        policy_number,
        client_id,
        agency_id,
        producer_id,
        carrier_id,
        lob_code,
        lob_category,
        state_code,
        loss_date,
        year(loss_date) as loss_year,
        reported_date,
        report_lag_days,
        loss_cause,
        claim_status,
        closed_date,
        days_open,
        adjuster_id,
        adjuster_name,
        indemnity_paid_amount,
        expense_paid_amount,
        total_paid_amount,
        payment_count,
        outstanding_reserve_amount,
        incurred_loss_amount
    from claims

)

select * from final
