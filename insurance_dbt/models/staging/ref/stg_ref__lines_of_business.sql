with

source as (

    select * from {{ source('ref', 'lines_of_business') }}

),

renamed as (

    select
        lob_code,
        lob_name,
        lob_category,
        nb_base_commission_rate,
        rn_base_commission_rate,
        avg_annual_premium,
        is_active,
        _loaded_at
    from source

)

select * from renamed
