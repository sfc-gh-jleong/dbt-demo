-- Producer share + agency retained must equal the agency commission on every line (to the cent).
select
    statement_line_id,
    agency_commission_amount,
    producer_commission_amount,
    agency_retained_amount
from {{ ref('fct_producer_commission_payouts') }}
where abs(producer_commission_amount + agency_retained_amount - agency_commission_amount) > 0.01
