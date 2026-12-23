-- Matches each statement line to the AMS policy term by policy number.
with

lines as (

    select * from {{ ref('int_commission_lines__normalized') }}

),

policies as (

    select * from {{ ref('int_policies__enriched') }}

),

final as (

    select
        lines.statement_line_id,
        lines.statement_id,
        lines.statement_reference,
        lines.carrier_id,
        lines.agency_id,
        lines.statement_period,
        lines.statement_date,
        lines.transaction_id,
        lines.policy_number,
        lines.raw_policy_number,
        policies.policy_id,
        policies.producer_id,
        policies.client_id,
        policies.lob_code,
        policies.business_type,
        lines.commission_type_code,
        lines.transaction_effective_date,
        lines.written_premium,
        lines.commission_rate,
        lines.commission_amount,
        lines.currency_code,
        case
            when policies.policy_id is null then 'Unmatched'
            when lines.was_policy_number_cleaned then 'Matched after cleanup'
            else 'Matched'
        end as match_status,
        lines._loaded_at
    from lines
    left join policies
        on lines.policy_number = policies.policy_number

)

select * from final
