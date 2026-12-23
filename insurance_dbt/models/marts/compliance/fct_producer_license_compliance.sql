-- Producer x state where the producer has in-force business: is the producer licensed and
-- appointed to write it? Restricted to the compliance team.
with

policies as (

    select * from {{ ref('int_policies__enriched') }}
    where policy_status = 'Active'

),

licenses as (

    select * from {{ ref('int_producers__license_status') }}

),

appointments as (

    select * from {{ ref('int_producers__carrier_appointments') }}

),

business_in_state as (

    select
        policies.producer_id,
        policies.state_code,
        count(*) as active_policy_count,
        sum(policies.written_premium) as active_written_premium,
        count_if(not coalesce(appointments.is_appointed, false)) as policies_without_appointment_count
    from policies
    left join appointments
        on policies.producer_id = appointments.producer_id
        and policies.carrier_id = appointments.carrier_id
    group by policies.producer_id, policies.state_code

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key(['business_in_state.producer_id', 'business_in_state.state_code']) }} as compliance_key,
        business_in_state.producer_id,
        business_in_state.state_code,
        business_in_state.active_policy_count,
        business_in_state.active_written_premium,
        business_in_state.policies_without_appointment_count,
        licenses.license_id,
        licenses.license_type,
        licenses.expiration_date as license_expiration_date,
        case
            when licenses.license_id is null then 'No license in state'
            when licenses.is_expired then 'Expired license'
            when business_in_state.policies_without_appointment_count > 0 then 'Missing carrier appointment'
            else 'Compliant'
        end as compliance_status
    from business_in_state
    left join licenses
        on business_in_state.producer_id = licenses.producer_id
        and business_in_state.state_code = licenses.state_code

)

select * from final
