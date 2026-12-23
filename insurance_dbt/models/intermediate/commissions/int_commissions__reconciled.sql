-- Expected vs received commission, one row per premium transaction (or orphan statement line).
-- This is the agency accounting team's monthly carrier reconciliation.
{{ config(materialized='table') }}

{% set tolerance = 1.00 %}

with

expected as (

    select * from {{ ref('int_commissions__expected') }}

),

received as (

    select * from {{ ref('int_commission_lines__matched_to_policy') }}

),

joined as (

    select
        coalesce(expected.transaction_id::varchar, 'L' || received.statement_line_id) as reconciliation_id,
        coalesce(expected.transaction_id, received.transaction_id) as transaction_id,
        received.statement_line_id,
        received.statement_id,
        coalesce(expected.policy_id, received.policy_id) as policy_id,
        coalesce(expected.policy_number, received.policy_number) as policy_number,
        coalesce(expected.agency_id, received.agency_id) as agency_id,
        coalesce(expected.producer_id, received.producer_id) as producer_id,
        coalesce(expected.carrier_id, received.carrier_id) as carrier_id,
        coalesce(expected.lob_code, received.lob_code) as lob_code,
        coalesce(expected.commission_type_code, received.commission_type_code) as commission_type_code,
        expected.transaction_date,
        expected.transaction_month,
        received.statement_period,
        coalesce(expected.written_premium, received.written_premium) as written_premium,
        expected.expected_commission_rate,
        received.commission_rate as received_commission_rate,
        expected.expected_commission_amount,
        received.commission_amount as received_commission_amount,
        received.match_status,
        greatest(
            coalesce(expected._loaded_at, received._loaded_at),
            coalesce(received._loaded_at, expected._loaded_at)
        ) as _loaded_at
    from expected
    full outer join received
        on expected.transaction_id = received.transaction_id

),

final as (

    select
        reconciliation_id,
        transaction_id,
        statement_line_id,
        statement_id,
        policy_id,
        policy_number,
        agency_id,
        producer_id,
        carrier_id,
        lob_code,
        commission_type_code,
        transaction_date,
        transaction_month,
        statement_period,
        written_premium,
        expected_commission_rate,
        received_commission_rate,
        expected_commission_amount,
        received_commission_amount,
        {{ to_money('coalesce(received_commission_amount, 0) - coalesce(expected_commission_amount, 0)') }} as commission_variance,
        match_status,
        case
            when statement_line_id is null
                and transaction_month >= dateadd(month, -1, date_trunc('month', current_date()))
                then 'Awaiting statement'
            when statement_line_id is null then 'Missing from statement'
            when expected_commission_amount is null then 'Unexpected payment'
            when abs(received_commission_amount - expected_commission_amount) <= {{ tolerance }} then 'Reconciled'
            when received_commission_amount < expected_commission_amount then 'Underpaid'
            else 'Overpaid'
        end as reconciliation_status,
        _loaded_at
    from joined

)

select * from final
