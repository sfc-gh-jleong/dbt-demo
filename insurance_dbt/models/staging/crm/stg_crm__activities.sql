with

source as (

    select * from {{ source('crm', 'activities') }}

),

renamed as (

    select
        activity_id,
        opportunity_id,
        producer_id,
        activity_type,
        activity_at,
        _loaded_at
    from source

)

select * from renamed
