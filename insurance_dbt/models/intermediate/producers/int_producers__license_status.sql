-- Producer state licenses with expiry flags and whether the license is in the producer's resident state.
with

licenses as (

    select * from {{ ref('stg_hr__producer_licenses') }}

),

producers as (

    select * from {{ ref('stg_ams__producers') }}

),

branches as (

    select * from {{ ref('stg_ams__branches') }}

),

final as (

    select
        licenses.license_id,
        licenses.producer_id,
        licenses.state_code,
        licenses.license_type,
        licenses.license_status,
        licenses.expiration_date,
        licenses.expiration_date < current_date() as is_expired,
        datediff(day, current_date(), licenses.expiration_date) as days_until_expiration,
        licenses.state_code = branches.state_code as is_resident_state,
        producers.is_active as is_producer_active
    from licenses
    inner join producers
        on licenses.producer_id = producers.producer_id
    left join branches
        on producers.branch_id = branches.branch_id

)

select * from final
