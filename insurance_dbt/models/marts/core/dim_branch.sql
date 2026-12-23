-- One row per branch office with its agency and region.
with

branches as (

    select * from {{ ref('stg_ams__branches') }}

),

agencies as (

    select * from {{ ref('stg_ams__agencies') }}

),

states as (

    select * from {{ ref('stg_ref__states') }}

),

final as (

    select
        branches.branch_id,
        branches.branch_name,
        branches.agency_id,
        agencies.agency_name,
        branches.city,
        branches.state_code,
        states.state_name,
        states.region,
        branches.opened_date
    from branches
    left join agencies
        on branches.agency_id = agencies.agency_id
    left join states
        on branches.state_code = states.state_code

)

select * from final
