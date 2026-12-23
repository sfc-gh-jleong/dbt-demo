with

source as (

    select * from {{ source('hr', 'producer_hierarchy') }}

),

renamed as (

    select
        producer_id,
        manager_producer_id,
        override_rate,
        effective_from,
        effective_to,
        _loaded_at
    from source

)

select * from renamed
