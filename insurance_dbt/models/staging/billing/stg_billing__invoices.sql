with

source as (

    select * from {{ source('billing', 'invoices') }}

),

renamed as (

    select
        invoice_id,
        policy_id,
        client_id,
        payment_plan_code,
        installment_number,
        invoice_date,
        due_date,
        invoice_status,
        invoice_status = 'Void' as is_void,
        _loaded_at
    from source

)

select * from renamed
