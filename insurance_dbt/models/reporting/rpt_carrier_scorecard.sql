-- Carrier x year scorecard: premium, commission, loss ratio and reconciliation exceptions (public, contracted).
with

carriers as (

    select * from {{ ref('dim_carrier') }}

),

commission as (

    select
        carrier_id,
        year(statement_period) as calendar_year,
        sum(written_premium) as written_premium,
        sum(commission_amount) as commission_revenue
    from {{ ref('agg_commission_by_carrier_month') }}
    group by 1, 2

),

losses as (

    select
        carrier_id,
        calendar_year,
        sum(earned_premium) as earned_premium,
        sum(incurred_loss_amount) as incurred_loss_amount
    from {{ ref('agg_loss_ratio') }}
    group by 1, 2

),

exceptions as (

    select
        carrier_id,
        year(coalesce(statement_period, transaction_month)) as calendar_year,
        count_if(is_exception) as reconciliation_exception_count,
        sum(iff(is_exception, commission_variance, 0)) as reconciliation_variance_amount
    from {{ ref('fct_commission_reconciliation') }}
    group by 1, 2

),

final as (

    select
        losses.calendar_year::int as calendar_year,
        carriers.carrier_id::int as carrier_id,
        carriers.carrier_name::varchar as carrier_name,
        carriers.tier_name::varchar as tier_name,
        {{ to_money('coalesce(commission.written_premium, 0)') }} as written_premium,
        {{ to_money('coalesce(commission.commission_revenue, 0)') }} as commission_revenue,
        ({{ safe_divide('commission.commission_revenue', 'commission.written_premium') }})::number(10, 4)
            as effective_commission_rate,
        ({{ safe_divide('losses.incurred_loss_amount', 'losses.earned_premium') }})::number(10, 4) as loss_ratio,
        coalesce(exceptions.reconciliation_exception_count, 0)::int as reconciliation_exception_count,
        {{ to_money('coalesce(exceptions.reconciliation_variance_amount, 0)') }} as reconciliation_variance_amount
    from losses
    inner join carriers
        on losses.carrier_id = carriers.carrier_id
    left join commission
        on losses.carrier_id = commission.carrier_id and losses.calendar_year = commission.calendar_year
    left join exceptions
        on losses.carrier_id = exceptions.carrier_id and losses.calendar_year = exceptions.calendar_year

)

select * from final
