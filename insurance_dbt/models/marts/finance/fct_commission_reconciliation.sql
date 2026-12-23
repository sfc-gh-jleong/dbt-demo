-- Carrier commission reconciliation: expected vs received per transaction (public, contracted).
with

reconciled as (

    select * from {{ ref('int_commissions__reconciled') }}

),

final as (

    select
        reconciliation_id::varchar as reconciliation_id,
        transaction_id::int as transaction_id,
        statement_line_id::int as statement_line_id,
        policy_id::int as policy_id,
        policy_number::varchar as policy_number,
        agency_id::int as agency_id,
        producer_id::int as producer_id,
        carrier_id::int as carrier_id,
        lob_code::varchar as lob_code,
        commission_type_code::varchar as commission_type_code,
        transaction_month::date as transaction_month,
        statement_period::date as statement_period,
        {{ to_money('written_premium') }} as written_premium,
        expected_commission_rate::number(6, 4) as expected_commission_rate,
        received_commission_rate::number(6, 4) as received_commission_rate,
        {{ to_money('expected_commission_amount') }} as expected_commission_amount,
        {{ to_money('received_commission_amount') }} as received_commission_amount,
        {{ to_money('commission_variance') }} as commission_variance,
        reconciliation_status::varchar as reconciliation_status,
        (reconciliation_status in ('Underpaid', 'Overpaid', 'Missing from statement', 'Unexpected payment'))::boolean
            as is_exception
    from reconciled

)

select * from final
