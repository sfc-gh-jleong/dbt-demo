-- Manager override commissions per statement line.
with

overrides as (

    select * from {{ ref('int_commissions__overrides') }}

),

final as (

    select
        statement_line_id,
        override_producer_id,
        writing_producer_id,
        agency_id,
        carrier_id,
        statement_period,
        statement_date,
        agency_commission_amount,
        override_rate,
        override_commission_amount
    from overrides

)

select * from final
