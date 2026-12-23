-- Producers with branch, agency, HR and hierarchy attributes.
with

producers as (

    select * from {{ ref('stg_ams__producers') }}

),

branches as (

    select * from {{ ref('stg_ams__branches') }}

),

agencies as (

    select * from {{ ref('stg_ams__agencies') }}

),

employees as (

    select * from {{ ref('stg_hr__employees') }}

),

hierarchy as (

    select * from {{ ref('int_producers__hierarchy_flattened') }}

),

final as (

    select
        producers.producer_id,
        producers.producer_code,
        producers.producer_name,
        producers.producer_type,
        producers.commission_split_pct,
        producers.hire_date,
        producers.termination_date,
        producers.producer_status,
        producers.is_active,
        datediff(year, producers.hire_date, current_date()) as tenure_years,
        producers.branch_id,
        branches.branch_name,
        branches.state_code as branch_state_code,
        branches.agency_id,
        agencies.agency_name,
        employees.job_title,
        hierarchy.manager_producer_id,
        hierarchy.senior_manager_producer_id,
        hierarchy.override_rate as manager_override_rate,
        hierarchy.hierarchy_level
    from producers
    left join branches
        on producers.branch_id = branches.branch_id
    left join agencies
        on branches.agency_id = agencies.agency_id
    left join employees
        on producers.employee_id = employees.employee_id
    left join hierarchy
        on producers.producer_id = hierarchy.producer_id

)

select * from final
