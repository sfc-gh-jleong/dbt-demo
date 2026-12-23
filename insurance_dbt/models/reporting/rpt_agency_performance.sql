-- Agency x month performance for the last 24 months (public, contracted, feeds the finance dashboard).
with

agencies as (

    select * from {{ ref('dim_agency') }}

),

premium as (

    select agency_id, transaction_month as month_start, sum(written_premium) as written_premium
    from {{ ref('fct_written_premium') }}
    group by 1, 2

),

commission as (

    select agency_id, statement_period as month_start, sum(commission_amount) as commission_revenue
    from {{ ref('agg_commission_by_carrier_month') }}
    group by 1, 2

),

in_force as (

    select agency_id, month_start, sum(policies_in_force_count) as policies_in_force_count
    from {{ ref('fct_policy_snapshot_monthly') }}
    group by 1, 2

),

retention as (

    select
        agency_id,
        expiration_month as month_start,
        {{ safe_divide('sum(renewed_policy_count)', 'sum(renewed_policy_count + lapsed_policy_count)') }} as retention_rate
    from {{ ref('fct_retention') }}
    group by 1, 2

),

final as (

    select
        in_force.month_start::date as month_start,
        agencies.agency_id::int as agency_id,
        agencies.agency_name::varchar as agency_name,
        agencies.hq_region::varchar as hq_region,
        {{ to_money('coalesce(premium.written_premium, 0)') }} as written_premium,
        {{ to_money('coalesce(commission.commission_revenue, 0)') }} as commission_revenue,
        in_force.policies_in_force_count::int as policies_in_force_count,
        retention.retention_rate::number(10, 4) as retention_rate
    from in_force
    inner join agencies
        on in_force.agency_id = agencies.agency_id
    left join premium
        on in_force.agency_id = premium.agency_id and in_force.month_start = premium.month_start
    left join commission
        on in_force.agency_id = commission.agency_id and in_force.month_start = commission.month_start
    left join retention
        on in_force.agency_id = retention.agency_id and in_force.month_start = retention.month_start
    where in_force.month_start >= dateadd(month, -24, date_trunc('month', current_date()))

)

select * from final
