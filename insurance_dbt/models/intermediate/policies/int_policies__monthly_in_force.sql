-- One row per policy term per month it was in force, with monthly earned premium.
-- Basis for in-force counts and earned premium (loss ratio denominator).
{{ config(materialized='table') }}

with

policies as (

    select * from {{ ref('int_policies__enriched') }}

),

bounds as (

    select date_trunc('month', min(effective_date))::date as first_month
    from policies

),

month_spine as (

    select dateadd(month, row_number() over (order by seq4()) - 1, bounds.first_month)::date as month_start
    from bounds
    cross join table(generator(rowcount => 240))

),

months as (

    select month_start
    from month_spine
    where month_start <= date_trunc('month', current_date())

),

final as (

    select
        months.month_start,
        policies.policy_id,
        policies.agency_id,
        policies.producer_id,
        policies.carrier_id,
        policies.lob_code,
        policies.lob_category,
        {{ to_money('policies.written_premium / policies.term_months') }} as monthly_earned_premium
    from policies
    inner join months
        on months.month_start >= date_trunc('month', policies.effective_date)
        and months.month_start < coalesce(policies.cancel_date, policies.expiration_date)

)

select * from final
