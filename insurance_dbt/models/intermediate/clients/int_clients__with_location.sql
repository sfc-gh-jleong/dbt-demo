-- Master client records with their primary location, region and contactability.
with

clients as (

    select * from {{ ref('int_clients__deduplicated') }}
    where is_master_record

),

locations as (

    select * from {{ ref('stg_ams__locations') }}

),

states as (

    select * from {{ ref('stg_ref__states') }}

),

contacts as (

    select * from {{ ref('int_clients__primary_contact') }}

),

primary_location as (

    select *
    from locations
    qualify row_number() over (
        partition by client_id
        order by iff(location_type = 'Additional Premises', 1, 0), location_id
    ) = 1

),

final as (

    select
        clients.client_id,
        clients.client_type,
        clients.client_name,
        clients.naics_sector,
        clients.date_of_birth,
        clients.primary_producer_id,
        clients.state_code,
        states.state_name,
        states.region,
        states.is_cat_exposed,
        primary_location.city,
        primary_location.postal_code,
        clients.source_system,
        clients.created_at,
        coalesce(contacts.contact_method_count, 0) as contact_method_count,
        contacts.contact_mobile is not null as has_mobile_phone
    from clients
    left join primary_location
        on clients.client_id = primary_location.client_id
    left join states
        on clients.state_code = states.state_code
    left join contacts
        on clients.client_id = contacts.client_id

)

select * from final
