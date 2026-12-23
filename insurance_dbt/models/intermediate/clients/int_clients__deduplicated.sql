-- Resolves duplicate client records (legacy AMS migration) to a single master client:
-- same normalized email + name, the earliest record wins.
with

clients as (

    select * from {{ ref('stg_ams__clients') }}

),

ranked as (

    select
        *,
        first_value(client_id) over (
            partition by email, lower(client_name)
            order by created_at, client_id
        ) as master_client_id
    from clients

),

final as (

    select
        client_id,
        master_client_id,
        client_id = master_client_id as is_master_record,
        client_type,
        client_name,
        first_name,
        last_name,
        business_name,
        naics_sector,
        date_of_birth,
        email,
        phone,
        primary_producer_id,
        state_code,
        source_system,
        created_at,
        updated_at
    from ranked

)

select * from final
