with

source as (

    select * from {{ source('ams', 'clients') }}

),

renamed as (

    select
        client_id,
        client_type,
        first_name,
        last_name,
        business_name,
        coalesce(business_name, first_name || ' ' || last_name) as client_name,
        naics_sector,
        date_of_birth,
        lower(trim(email)) as email,
        phone,
        primary_producer_id,
        state_code,
        source_system,
        created_at,
        _updated_at as updated_at,
        _loaded_at
    from source

)

select * from renamed
