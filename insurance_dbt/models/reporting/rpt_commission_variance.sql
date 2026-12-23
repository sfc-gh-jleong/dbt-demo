-- Commission reconciliation exceptions by statement period, carrier and agency (public, contracted).
with

reconciliation as (

    select * from {{ ref('fct_commission_reconciliation') }}
    where is_exception

),

carriers as (

    select * from {{ ref('dim_carrier') }}

),

agencies as (

    select * from {{ ref('dim_agency') }}

),

summarized as (

    select
        coalesce(statement_period, transaction_month) as period_month,
        carrier_id,
        agency_id,
        reconciliation_status,
        count(*) as exception_count,
        sum(expected_commission_amount) as expected_commission_amount,
        sum(received_commission_amount) as received_commission_amount,
        sum(commission_variance) as commission_variance
    from reconciliation
    group by 1, 2, 3, 4

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key([
            'summarized.period_month', 'summarized.carrier_id', 'summarized.agency_id', 'summarized.reconciliation_status'
        ]) }}::varchar as variance_key,
        summarized.period_month::date as period_month,
        summarized.carrier_id::int as carrier_id,
        carriers.carrier_name::varchar as carrier_name,
        summarized.agency_id::int as agency_id,
        agencies.agency_name::varchar as agency_name,
        summarized.reconciliation_status::varchar as reconciliation_status,
        summarized.exception_count::int as exception_count,
        {{ to_money('summarized.expected_commission_amount') }} as expected_commission_amount,
        {{ to_money('summarized.received_commission_amount') }} as received_commission_amount,
        {{ to_money('summarized.commission_variance') }} as commission_variance
    from summarized
    left join carriers
        on summarized.carrier_id = carriers.carrier_id
    left join agencies
        on summarized.agency_id = agencies.agency_id

)

select * from final
