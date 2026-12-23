-- Commission statement lines with their statement header (carrier, agency, period).
with

lines as (

    select * from {{ ref('stg_carrier__commission_statement_lines') }}

),

statements as (

    select * from {{ ref('stg_carrier__commission_statements') }}

),

final as (

    select
        lines.statement_line_id,
        lines.statement_id,
        statements.statement_reference,
        statements.carrier_id,
        statements.agency_id,
        statements.statement_period,
        statements.statement_date,
        lines.policy_number,
        lines.raw_policy_number,
        lines.raw_policy_number != lines.policy_number as was_policy_number_cleaned,
        -- The AMS transaction id travels to the carrier with the policy download and comes back on the statement.
        try_to_number(substr(lines.carrier_transaction_ref, 3)) as transaction_id,
        lines.commission_type_code,
        lines.transaction_effective_date,
        lines.written_premium,
        lines.commission_rate,
        lines.commission_amount,
        lines.currency_code,
        lines._loaded_at
    from lines
    inner join statements
        on lines.statement_id = statements.statement_id

)

select * from final
