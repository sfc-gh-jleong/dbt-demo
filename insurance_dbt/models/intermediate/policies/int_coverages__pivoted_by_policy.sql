-- Coverage summary per policy term (limits, deductibles, coverage list).
with

coverages as (

    select * from {{ ref('stg_ams__coverages') }}

),

final as (

    select
        policy_id,
        count(*) as coverage_count,
        sum(limit_amount) as total_limit_amount,
        max(limit_amount) as max_limit_amount,
        max(deductible_amount) as max_deductible_amount,
        sum(coverage_premium) as total_coverage_premium,
        listagg(coverage_code, ', ') within group (order by coverage_code) as coverage_codes
    from coverages
    group by policy_id

)

select * from final
