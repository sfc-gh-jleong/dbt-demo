-- Invoice totals by line type, payments applied, balance due and payment timeliness.
with

invoices as (

    select * from {{ ref('stg_billing__invoices') }}

),

lines as (

    select * from {{ ref('stg_billing__invoice_lines') }}

),

payments as (

    select * from {{ ref('stg_billing__payments') }}

),

line_totals as (

    select
        invoice_id,
        sum(iff(line_type = 'Premium', line_amount, 0)) as premium_amount,
        sum(iff(line_type = 'Premium Tax', line_amount, 0)) as tax_amount,
        sum(iff(line_type = 'Installment Fee', line_amount, 0)) as fee_amount,
        sum(line_amount) as invoice_total_amount
    from lines
    group by invoice_id

),

payment_totals as (

    select
        invoice_id,
        sum(payment_amount) as amount_paid,
        max(payment_date) as last_payment_date,
        count(*) as payment_count
    from payments
    group by invoice_id

),

final as (

    select
        invoices.invoice_id,
        invoices.policy_id,
        invoices.client_id,
        invoices.payment_plan_code,
        invoices.installment_number,
        invoices.invoice_date,
        invoices.due_date,
        invoices.invoice_status,
        invoices.is_void,
        coalesce(line_totals.premium_amount, 0) as premium_amount,
        coalesce(line_totals.tax_amount, 0) as tax_amount,
        coalesce(line_totals.fee_amount, 0) as fee_amount,
        coalesce(line_totals.invoice_total_amount, 0) as invoice_total_amount,
        coalesce(payment_totals.amount_paid, 0) as amount_paid,
        iff(
            invoices.is_void, 0,
            coalesce(line_totals.invoice_total_amount, 0) - coalesce(payment_totals.amount_paid, 0)
        ) as balance_due,
        coalesce(payment_totals.payment_count, 0) as payment_count,
        payment_totals.last_payment_date,
        datediff(day, invoices.invoice_date, payment_totals.last_payment_date) as days_to_pay,
        coalesce(payment_totals.last_payment_date > invoices.due_date, false) as was_paid_late
    from invoices
    left join line_totals
        on invoices.invoice_id = line_totals.invoice_id
    left join payment_totals
        on invoices.invoice_id = payment_totals.invoice_id

)

select * from final
