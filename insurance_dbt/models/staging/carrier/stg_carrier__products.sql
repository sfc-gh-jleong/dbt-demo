with

source as (

    select * from {{ source('carrier', 'products') }}

),

renamed as (

    select
        product_id,
        carrier_id,
        lob_code,
        product_name,
        is_admitted,
        _loaded_at
    from source

)

select * from renamed
