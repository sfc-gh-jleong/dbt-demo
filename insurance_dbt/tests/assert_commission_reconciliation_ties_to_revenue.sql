-- Every dollar on a carrier statement must show up in the reconciliation.
-- Returns a row (= failure) when the two totals differ by more than $1.
with

revenue as (

    select sum(commission_amount) as total_commission
    from {{ ref('fct_commission_revenue') }}

),

reconciliation as (

    select sum(received_commission_amount) as total_commission
    from {{ ref('fct_commission_reconciliation') }}

)

select
    revenue.total_commission as revenue_total,
    reconciliation.total_commission as reconciliation_total
from revenue
cross join reconciliation
where abs(coalesce(revenue.total_commission, 0) - coalesce(reconciliation.total_commission, 0)) > 1
