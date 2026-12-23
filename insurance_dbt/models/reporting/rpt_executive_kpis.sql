-- Network-wide monthly KPIs for the executive scorecard (public, contracted).
with

premium as (

    select transaction_month as month_start, sum(written_premium) as written_premium
    from {{ ref('fct_written_premium') }}
    group by 1

),

commission as (

    select statement_period as month_start, sum(commission_amount) as commission_revenue
    from {{ ref('fct_commission_revenue') }}
    group by 1

),

in_force as (

    select
        month_start,
        sum(policies_in_force_count) as policies_in_force_count,
        sum(earned_premium) as earned_premium
    from {{ ref('fct_policy_snapshot_monthly') }}
    group by 1

),

retention as (

    select
        expiration_month as month_start,
        {{ safe_divide('sum(renewed_policy_count)', 'sum(renewed_policy_count + lapsed_policy_count)') }} as retention_rate
    from {{ ref('fct_retention') }}
    group by 1

),

losses as (

    select date_trunc('month', loss_date)::date as month_start, sum(incurred_loss_amount) as incurred_loss_amount
    from {{ ref('fct_claims') }}
    group by 1

),

final as (

    select
        in_force.month_start::date as month_start,
        {{ to_money('coalesce(premium.written_premium, 0)') }} as written_premium,
        {{ to_money('coalesce(commission.commission_revenue, 0)') }} as commission_revenue,
        in_force.policies_in_force_count::int as policies_in_force_count,
        {{ to_money('in_force.earned_premium') }} as earned_premium,
        {{ to_money('coalesce(losses.incurred_loss_amount, 0)') }} as incurred_loss_amount,
        ({{ safe_divide('coalesce(losses.incurred_loss_amount, 0)', 'in_force.earned_premium') }})::number(10, 4) as loss_ratio,
        retention.retention_rate::number(10, 4) as retention_rate
    from in_force
    left join premium
        on in_force.month_start = premium.month_start
    left join commission
        on in_force.month_start = commission.month_start
    left join retention
        on in_force.month_start = retention.month_start
    left join losses
        on in_force.month_start = losses.month_start

)

select * from final
