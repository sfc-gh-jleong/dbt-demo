-- Monthly commission revenue by carrier and agency, with effective rate and unmatched lines.
with

revenue as (

    select * from {{ ref('fct_commission_revenue') }}

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key(['statement_period', 'carrier_id', 'agency_id']) }} as carrier_month_key,
        statement_period,
        carrier_id,
        agency_id,
        count(*) as statement_line_count,
        count_if(match_status = 'Unmatched') as unmatched_line_count,
        sum(written_premium) as written_premium,
        sum(commission_amount) as commission_amount,
        {{ safe_divide('sum(commission_amount)', 'sum(written_premium)') }} as effective_commission_rate
    from revenue
    group by statement_period, carrier_id, agency_id

)

select * from final
