-- Trailing-12-month producer leaderboard, ranked within each agency (public, contracted).
with

producers as (

    select * from {{ ref('dim_producer') }}

),

scorecard as (

    select
        producer_id,
        sum(new_business_premium) as new_business_premium,
        sum(renewal_premium) as renewal_premium,
        sum(producer_commission_amount) as producer_commission_amount,
        sum(quote_count) as quote_count,
        sum(bound_quote_count) as bound_quote_count
    from {{ ref('agg_producer_scorecard') }}
    where month_start >= dateadd(month, -12, date_trunc('month', current_date()))
    group by producer_id

),

final as (

    select
        producers.producer_id::int as producer_id,
        producers.producer_name::varchar as producer_name,
        producers.producer_type::varchar as producer_type,
        producers.agency_id::int as agency_id,
        producers.agency_name::varchar as agency_name,
        {{ to_money('scorecard.new_business_premium') }} as new_business_premium_t12m,
        {{ to_money('scorecard.renewal_premium') }} as renewal_premium_t12m,
        {{ to_money('scorecard.producer_commission_amount') }} as producer_commission_t12m,
        ({{ safe_divide('scorecard.bound_quote_count', 'scorecard.quote_count') }})::number(10, 4) as quote_bind_rate_t12m,
        rank() over (
            partition by producers.agency_id order by scorecard.new_business_premium desc
        )::int as agency_rank
    from scorecard
    inner join producers
        on scorecard.producer_id = producers.producer_id
    where producers.is_active

)

select * from final
