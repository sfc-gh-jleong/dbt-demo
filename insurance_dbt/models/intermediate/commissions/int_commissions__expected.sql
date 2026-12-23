-- What the agency *should* be paid: written premium x contracted rate in effect on the policy's
-- effective date (new business vs renewal schedule).
{{ config(materialized='table') }}

with

transactions as (

    select * from {{ ref('int_policy_transactions__signed_premium') }}

),

schedules as (

    select * from {{ ref('int_commission_schedules__ranges') }}

),

final as (

    select
        transactions.transaction_id,
        transactions.policy_id,
        transactions.policy_number,
        transactions.agency_id,
        transactions.producer_id,
        transactions.carrier_id,
        transactions.lob_code,
        transactions.business_type,
        transactions.commission_type_code,
        transactions.transaction_date,
        transactions.transaction_month,
        transactions.written_premium,
        schedules.schedule_id,
        schedules.commission_rate as expected_commission_rate,
        {{ to_money('transactions.written_premium * schedules.commission_rate') }} as expected_commission_amount,
        transactions._loaded_at
    from transactions
    left join schedules
        on transactions.carrier_id = schedules.carrier_id
        and transactions.lob_code = schedules.lob_code
        and transactions.business_type = schedules.business_type
        and transactions.policy_effective_date between schedules.effective_from and schedules.effective_to

)

select * from final
