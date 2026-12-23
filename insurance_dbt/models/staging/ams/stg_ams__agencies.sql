with

source as (

    select * from {{ source('ams', 'agencies') }}

),

renamed as (

    select
        agency_id,
        agency_code,
        agency_name,
        agency_type,
        hq_state as hq_state_code,
        founded_date,
        agency_status,
        _loaded_at
    from source

)

select * from renamed
