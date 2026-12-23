-- Whether each producer is currently appointed with each carrier.
with

appointments as (

    select * from {{ ref('stg_carrier__carrier_appointments') }}

),

final as (

    select
        producer_id,
        carrier_id,
        boolor_agg(appointment_status = 'Appointed') as is_appointed,
        min(appointed_date) as first_appointed_date,
        max(terminated_date) as last_terminated_date
    from appointments
    group by producer_id, carrier_id

)

select * from final
