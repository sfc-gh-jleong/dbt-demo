with

source as (

    select * from {{ source('ams', 'locations') }}

),

renamed as (

    select
        location_id,
        client_id,
        location_type,
        address_line_1,
        city,
        state_code,
        postal_code,
        _loaded_at
    from source

)

select * from renamed
