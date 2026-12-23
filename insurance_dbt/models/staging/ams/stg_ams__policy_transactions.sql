with

source as (

    select * from {{ source('ams', 'policy_transactions') }}

),

renamed as (

    select
        transaction_id,
        policy_id,
        upper(transaction_type) as transaction_type,
        transaction_date,
        transaction_effective_date,
        premium_change,
        entered_at,
        _loaded_at
    from source

)

select * from renamed
