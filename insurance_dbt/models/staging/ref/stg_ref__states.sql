with

source as (

    select * from {{ source('ref', 'states') }}

),

renamed as (

    select
        state_code,
        state_name,
        region,
        is_cat_exposed,
        _loaded_at
    from source

)

select * from renamed
