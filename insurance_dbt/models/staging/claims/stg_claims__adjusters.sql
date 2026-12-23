with

source as (

    select * from {{ source('claims', 'adjusters') }}

),

renamed as (

    select
        adjuster_id,
        carrier_id,
        adjuster_name,
        region,
        _loaded_at
    from source

)

select * from renamed
