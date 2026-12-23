with

source as (

    select * from {{ source('carrier', 'commission_schedules') }}

),

renamed as (

    select
        schedule_id,
        carrier_id,
        lob_code,
        state_code,
        business_type,
        commission_rate,
        effective_from,
        effective_to is null as is_current,
        coalesce(effective_to, '9999-12-31'::date) as effective_to,
        _updated_at as updated_at,
        _loaded_at
    from source

)

select * from renamed
