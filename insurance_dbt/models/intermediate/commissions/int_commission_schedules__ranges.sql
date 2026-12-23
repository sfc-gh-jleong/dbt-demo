-- Contracted commission rate periods with versioning and the change from the prior rate.
with

schedules as (

    select * from {{ ref('stg_carrier__commission_schedules') }}

),

final as (

    select
        schedule_id,
        carrier_id,
        lob_code,
        business_type,
        commission_rate,
        effective_from,
        effective_to,
        is_current,
        row_number() over (
            partition by carrier_id, lob_code, business_type order by effective_from
        ) as rate_version,
        commission_rate - lag(commission_rate) over (
            partition by carrier_id, lob_code, business_type order by effective_from
        ) as rate_change
    from schedules

)

select * from final
