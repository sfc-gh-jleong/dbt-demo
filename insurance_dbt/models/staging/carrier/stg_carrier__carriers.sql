with

source as (

    select * from {{ source('carrier', 'carriers') }}

),

renamed as (

    select
        carrier_id,
        carrier_name,
        am_best_rating,
        tier_code,
        hq_state as hq_state_code,
        naic_code,
        is_active,
        _loaded_at
    from source

)

select * from renamed
