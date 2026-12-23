with

source as (

    select * from {{ source('ams', 'client_contacts') }}

),

renamed as (

    select
        contact_id,
        client_id,
        contact_type,
        contact_value,
        is_primary,
        _loaded_at
    from source

)

select * from renamed
