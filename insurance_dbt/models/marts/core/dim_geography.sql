-- One row per state with the network's footprint (branches, clients).
with

states as (

    select * from {{ ref('stg_ref__states') }}

),

branches as (

    select * from {{ ref('stg_ams__branches') }}

),

clients as (

    select * from {{ ref('int_clients__with_location') }}

),

branch_counts as (

    select state_code, count(*) as branch_count
    from branches
    group by state_code

),

client_counts as (

    select state_code, count(*) as client_count
    from clients
    group by state_code

),

final as (

    select
        states.state_code,
        states.state_name,
        states.region,
        states.is_cat_exposed,
        coalesce(branch_counts.branch_count, 0) as branch_count,
        coalesce(client_counts.client_count, 0) as client_count
    from states
    left join branch_counts
        on states.state_code = branch_counts.state_code
    left join client_counts
        on states.state_code = client_counts.state_code

)

select * from final
