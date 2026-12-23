-- Customer payments received (incremental on ingestion time).
{{
    config(
        materialized='incremental',
        unique_key='payment_id',
        incremental_strategy='merge',
        on_schema_change='append_new_columns'
    )
}}

with

payments as (

    select * from {{ ref('stg_billing__payments') }}
    {{ incremental_loaded_at_filter() }}

),

invoices as (

    select * from {{ ref('int_invoices__totals') }}

),

final as (

    select
        payments.payment_id,
        payments.invoice_id,
        invoices.policy_id,
        invoices.client_id,
        payments.payment_date,
        payments.payment_amount,
        payments.payment_method,
        payments.payment_date > invoices.due_date as is_late_payment,
        payments._loaded_at
    from payments
    inner join invoices
        on payments.invoice_id = invoices.invoice_id

)

select * from final
