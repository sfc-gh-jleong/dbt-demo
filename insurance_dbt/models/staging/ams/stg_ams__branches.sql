with

source as (

    select * from {{ source('ams', 'branches') }}

),

renamed as (

    select
        branch_id,
        agency_id,
        branch_name,
        city,
        state_code,
        opened_date,
        _loaded_at
    from source

)

select * from renamed
