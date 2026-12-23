with

source as (

    select * from {{ source('crm', 'opportunities') }}

),

renamed as (

    select
        opportunity_id,
        lead_id,
        client_id,
        producer_id,
        lob_code,
        stage,
        estimated_premium,
        stage like 'Closed%' as is_closed,
        stage = 'Closed Won' as is_won,
        created_at,
        closed_at,
        _loaded_at
    from source

)

select * from renamed
