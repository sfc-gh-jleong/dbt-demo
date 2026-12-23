-- Point-in-time status of each policy term as of today. Ephemeral: inlined into dim_policy.
{{ config(materialized='ephemeral') }}

with

policies as (

    select * from {{ ref('stg_ams__policies') }}

),

status as (

    select
        policy_id,
        current_date() as as_of_date,
        policy_status = 'Active'
            and effective_date <= current_date()
            and expiration_date > current_date() as is_in_force,
        datediff(day, effective_date, expiration_date) as term_days,
        datediff(day, effective_date, least(coalesce(cancel_date, expiration_date), current_date())) as days_elapsed,
        expiration_date
    from policies

),

final as (

    select
        policy_id,
        as_of_date,
        is_in_force,
        term_days,
        days_elapsed,
        iff(is_in_force, datediff(day, current_date(), expiration_date), null) as days_to_expiration,
        coalesce(is_in_force and datediff(day, current_date(), expiration_date) <= 60, false) as is_expiring_soon
    from status

)

select * from final
