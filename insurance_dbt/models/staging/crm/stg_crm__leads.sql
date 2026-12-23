with

source as (

    select * from {{ source('crm', 'leads') }}

),

renamed as (

    select
        lead_id,
        campaign_id,
        assigned_producer_id,
        converted_client_id,
        first_name,
        last_name,
        lower(email) as email,
        lead_source,
        lead_status,
        created_at,
        _loaded_at
    from source

)

select * from renamed
