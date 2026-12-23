-- Open agency-billed receivables with aging bucket.
with

aging as (

    select * from {{ ref('int_invoices__aging') }}

),

policies as (

    select * from {{ ref('int_policies__enriched') }}

),

final as (

    select
        aging.invoice_id,
        aging.policy_id,
        aging.client_id,
        policies.agency_id,
        policies.producer_id,
        policies.carrier_id,
        aging.invoice_date,
        aging.due_date,
        aging.invoice_total_amount,
        aging.balance_due,
        aging.days_past_due,
        aging.aging_bucket
    from aging
    inner join policies
        on aging.policy_id = policies.policy_id
    where aging.balance_due > 0

)

select * from final
