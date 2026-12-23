-- Paid-to-date indemnity and expense per claim.
with

payments as (

    select * from {{ ref('stg_claims__claim_payments') }}

),

final as (

    select
        claim_id,
        sum(iff(payment_type = 'Indemnity', payment_amount, 0)) as indemnity_paid_amount,
        sum(iff(payment_type = 'Expense', payment_amount, 0)) as expense_paid_amount,
        sum(payment_amount) as total_paid_amount,
        count(*) as payment_count,
        min(payment_date) as first_payment_date,
        max(payment_date) as last_payment_date
    from payments
    group by claim_id

)

select * from final
