with

source as (

    select * from {{ source('claims', 'claim_payments') }}

),

renamed as (

    select
        claim_payment_id,
        claim_id,
        payment_date,
        payment_type,
        payment_amount,
        _loaded_at
    from source

)

select * from renamed
