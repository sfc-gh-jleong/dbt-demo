with

source as (

    select * from {{ source('ref', 'carrier_tiers') }}

),

renamed as (

    select
        tier_code,
        tier_name,
        min_annual_written_premium,
        contingent_bonus_rate,
        _loaded_at
    from source

)

select * from renamed
