-- Workshop exercise (Module 3): a new mart. Slim CI builds only this model and its tests,
-- deferring every upstream ref to production.
-- Written premium by month, state and line category: where is the network growing?
with

transactions as (

    select * from {{ ref('fct_policy_transactions') }}

),

geography as (

    select * from {{ ref('dim_geography') }}

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key(['transactions.transaction_month', 'transactions.state_code', 'transactions.lob_category']) }}
            as state_premium_key,
        transactions.transaction_month,
        transactions.state_code,
        geography.state_name,
        geography.region,
        transactions.lob_category,
        count(*) as transaction_count,
        sum(transactions.written_premium) as written_premium,
        sum(iff(transactions.business_type = 'NB', transactions.written_premium, 0)) as new_business_premium
    from transactions
    left join geography
        on transactions.state_code = geography.state_code
    group by all

)

select * from final
