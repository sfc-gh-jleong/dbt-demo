-- Accounts-receivable aging buckets for non-void invoices as of today.
with

totals as (

    select * from {{ ref('int_invoices__totals') }}
    where not is_void

),

final as (

    select
        invoice_id,
        policy_id,
        client_id,
        invoice_date,
        due_date,
        invoice_total_amount,
        balance_due,
        greatest(datediff(day, due_date, current_date()), 0) as days_past_due,
        case
            when balance_due <= 0 then 'Paid'
            when current_date() <= due_date then 'Current'
            when datediff(day, due_date, current_date()) <= 30 then '1-30'
            when datediff(day, due_date, current_date()) <= 60 then '31-60'
            when datediff(day, due_date, current_date()) <= 90 then '61-90'
            else '90+'
        end as aging_bucket
    from totals

)

select * from final
