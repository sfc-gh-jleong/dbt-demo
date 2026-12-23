-- One row per producer with hierarchy, licensing and appointment summary.
with

producers as (

    select * from {{ ref('int_producers__enriched') }}

),

licenses as (

    select * from {{ ref('int_producers__license_status') }}

),

appointments as (

    select * from {{ ref('int_producers__carrier_appointments') }}

),

license_summary as (

    select
        producer_id,
        count(*) as license_count,
        count_if(is_expired) as expired_license_count,
        boolor_agg(is_resident_state and not is_expired) as has_active_resident_license
    from licenses
    group by producer_id

),

appointment_summary as (

    select producer_id, count_if(is_appointed) as active_appointment_count
    from appointments
    group by producer_id

),

final as (

    select
        producers.producer_id::int as producer_id,
        producers.producer_code::varchar as producer_code,
        producers.producer_name::varchar as producer_name,
        producers.producer_type::varchar as producer_type,
        producers.producer_status::varchar as producer_status,
        producers.is_active::boolean as is_active,
        producers.hire_date::date as hire_date,
        producers.termination_date::date as termination_date,
        producers.tenure_years::int as tenure_years,
        producers.commission_split_pct::number(6, 4) as commission_split_pct,
        producers.branch_id::int as branch_id,
        producers.branch_name::varchar as branch_name,
        producers.agency_id::int as agency_id,
        producers.agency_name::varchar as agency_name,
        producers.manager_producer_id::int as manager_producer_id,
        producers.hierarchy_level::int as hierarchy_level,
        coalesce(license_summary.license_count, 0)::int as license_count,
        coalesce(license_summary.expired_license_count, 0)::int as expired_license_count,
        coalesce(license_summary.has_active_resident_license, false)::boolean as has_active_resident_license,
        coalesce(appointment_summary.active_appointment_count, 0)::int as active_appointment_count
    from producers
    left join license_summary
        on producers.producer_id = license_summary.producer_id
    left join appointment_summary
        on producers.producer_id = appointment_summary.producer_id

)

select * from final
