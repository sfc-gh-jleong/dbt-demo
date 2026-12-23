-- Producer x month scorecard: production, commission earned, quoting and pipeline.
with

transactions as (

    select
        producer_id,
        transaction_month as month_start,
        sum(iff(business_type = 'NB', written_premium, 0)) as new_business_premium,
        sum(iff(business_type = 'RN', written_premium, 0)) as renewal_premium,
        count_if(is_inception and business_type = 'NB') as new_policies_count
    from {{ ref('fct_policy_transactions') }}
    group by 1, 2

),

payouts as (

    select
        producer_id,
        statement_period as month_start,
        sum(producer_commission_amount) as producer_commission_amount
    from {{ ref('fct_producer_commission_payouts') }}
    group by 1, 2

),

quotes as (

    select
        producer_id,
        quote_month as month_start,
        count(*) as quote_count,
        count_if(is_bound) as bound_quote_count
    from {{ ref('fct_quotes') }}
    group by 1, 2

),

pipeline as (

    select
        producer_id,
        created_month as month_start,
        count(*) as opportunity_count,
        count_if(is_won) as won_opportunity_count
    from {{ ref('fct_sales_pipeline') }}
    group by 1, 2

),

spine as (

    select producer_id, month_start from transactions
    union
    select producer_id, month_start from payouts
    union
    select producer_id, month_start from quotes
    union
    select producer_id, month_start from pipeline

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key(['spine.producer_id', 'spine.month_start']) }} as scorecard_key,
        spine.producer_id,
        spine.month_start,
        coalesce(transactions.new_business_premium, 0) as new_business_premium,
        coalesce(transactions.renewal_premium, 0) as renewal_premium,
        coalesce(transactions.new_policies_count, 0) as new_policies_count,
        coalesce(payouts.producer_commission_amount, 0) as producer_commission_amount,
        coalesce(quotes.quote_count, 0) as quote_count,
        coalesce(quotes.bound_quote_count, 0) as bound_quote_count,
        {{ safe_divide('quotes.bound_quote_count', 'quotes.quote_count') }} as quote_bind_rate,
        coalesce(pipeline.opportunity_count, 0) as opportunity_count,
        coalesce(pipeline.won_opportunity_count, 0) as won_opportunity_count
    from spine
    left join transactions
        on spine.producer_id = transactions.producer_id and spine.month_start = transactions.month_start
    left join payouts
        on spine.producer_id = payouts.producer_id and spine.month_start = payouts.month_start
    left join quotes
        on spine.producer_id = quotes.producer_id and spine.month_start = quotes.month_start
    left join pipeline
        on spine.producer_id = pipeline.producer_id and spine.month_start = pipeline.month_start

)

select * from final
