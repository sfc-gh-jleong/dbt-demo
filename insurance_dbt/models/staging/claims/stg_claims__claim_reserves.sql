with

source as (

    select * from {{ source('claims', 'claim_reserves') }}

),

renamed as (

    select
        reserve_id,
        claim_id,
        reserve_date,
        reserve_type,
        reserve_amount,
        _loaded_at
    from source

)

select * from renamed
