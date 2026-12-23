-- One row per master client. PII (email, phone, date of birth) is deliberately left out of
-- the mart; the age band is enough for analytics.
with

clients as (

    select * from {{ ref('int_clients__with_location') }}

),

tenure as (

    select * from {{ ref('int_clients__policy_tenure') }}

),

final as (

    select
        clients.client_id,
        clients.client_type,
        clients.client_name,
        clients.naics_sector,
        case
            when clients.date_of_birth is null then null
            when datediff(year, clients.date_of_birth, current_date()) < 30 then '18-29'
            when datediff(year, clients.date_of_birth, current_date()) < 45 then '30-44'
            when datediff(year, clients.date_of_birth, current_date()) < 65 then '45-64'
            else '65+'
        end as age_band,
        clients.state_code,
        clients.state_name,
        clients.region,
        clients.city,
        clients.postal_code,
        clients.primary_producer_id,
        clients.source_system,
        clients.created_at,
        clients.has_mobile_phone,
        tenure.first_policy_date,
        coalesce(tenure.active_policy_count, 0) as active_policy_count,
        coalesce(tenure.active_lines_count, 0) as active_lines_count,
        coalesce(tenure.active_written_premium, 0) as active_written_premium,
        coalesce(tenure.lifetime_written_premium, 0) as lifetime_written_premium,
        coalesce(tenure.active_lines_count, 0) >= 2 as is_multi_line,
        case
            when coalesce(tenure.active_policy_count, 0) = 0 then 'Inactive'
            when tenure.active_written_premium >= 10000 then 'Key Account'
            when tenure.active_lines_count >= 2 then 'Multi-line'
            else 'Mono-line'
        end as client_segment
    from clients
    left join tenure
        on clients.client_id = tenure.client_id

)

select * from final
