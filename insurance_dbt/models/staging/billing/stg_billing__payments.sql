with

source as (

    select * from {{ source('billing', 'payments') }}

),

renamed as (

    select
        payment_id,
        invoice_id,
        payment_date,
        payment_amount,
        payment_method,
        _loaded_at
    from source

)

select * from renamed
