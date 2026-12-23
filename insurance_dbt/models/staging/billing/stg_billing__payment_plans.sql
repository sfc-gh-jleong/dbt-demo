with

source as (

    select * from {{ source('billing', 'payment_plans') }}

),

renamed as (

    select
        payment_plan_code,
        payment_plan_name,
        installment_count,
        installment_fee,
        _loaded_at
    from source

)

select * from renamed
