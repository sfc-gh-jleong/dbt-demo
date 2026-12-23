-- One row per agency with headquarters region and current size.
with

agencies as (

    select * from {{ ref('stg_ams__agencies') }}

),

states as (

    select * from {{ ref('stg_ref__states') }}

),

branches as (

    select * from {{ ref('stg_ams__branches') }}

),

producers as (

    select * from {{ ref('int_producers__enriched') }}

),

branch_counts as (

    select agency_id, count(*) as branch_count
    from branches
    group by agency_id

),

producer_counts as (

    select agency_id, count_if(is_active) as active_producer_count
    from producers
    group by agency_id

),

final as (

    select
        agencies.agency_id::int as agency_id,
        agencies.agency_code::varchar as agency_code,
        agencies.agency_name::varchar as agency_name,
        agencies.agency_type::varchar as agency_type,
        agencies.hq_state_code::varchar as hq_state_code,
        states.state_name::varchar as hq_state_name,
        states.region::varchar as hq_region,
        agencies.founded_date::date as founded_date,
        agencies.agency_status::varchar as agency_status,
        coalesce(branch_counts.branch_count, 0)::int as branch_count,
        coalesce(producer_counts.active_producer_count, 0)::int as active_producer_count
    from agencies
    left join states
        on agencies.hq_state_code = states.state_code
    left join branch_counts
        on agencies.agency_id = branch_counts.agency_id
    left join producer_counts
        on agencies.agency_id = producer_counts.agency_id

)

select * from final
