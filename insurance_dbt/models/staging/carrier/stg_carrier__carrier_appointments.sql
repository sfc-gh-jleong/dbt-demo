with

source as (

    select * from {{ source('carrier', 'carrier_appointments') }}

),

renamed as (

    select
        appointment_id,
        carrier_id,
        producer_id,
        state_code,
        appointment_status,
        appointed_date,
        terminated_date,
        _loaded_at
    from source

)

select * from renamed
