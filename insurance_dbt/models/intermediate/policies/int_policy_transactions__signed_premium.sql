-- Premium transactions in accounting terms: signed written premium, mapped to the
-- commission type the carrier will pay on, with the policy's agency/line attributes.
with

transactions as (

    select * from {{ ref('stg_ams__policy_transactions') }}

),

policies as (

    select * from {{ ref('int_policies__enriched') }}

),

final as (

    select
        transactions.transaction_id,
        transactions.policy_id,
        policies.policy_number,
        transactions.transaction_type,
        case transactions.transaction_type
            when 'NEW' then 'NB'
            when 'RENEW' then 'RN'
            when 'ENDORSE' then 'ENDT'
            else 'CANC'
        end as commission_type_code,
        policies.business_type,
        transactions.transaction_date,
        date_trunc('month', transactions.transaction_date)::date as transaction_month,
        transactions.transaction_effective_date,
        policies.effective_date as policy_effective_date,
        policies.client_id,
        policies.producer_id,
        policies.branch_id,
        policies.agency_id,
        policies.carrier_id,
        policies.product_id,
        policies.lob_code,
        policies.lob_category,
        policies.state_code,
        transactions.premium_change as written_premium,
        transactions.transaction_type in ('NEW', 'RENEW') as is_inception,
        transactions._loaded_at
    from transactions
    inner join policies
        on transactions.policy_id = policies.policy_id

)

select * from final
