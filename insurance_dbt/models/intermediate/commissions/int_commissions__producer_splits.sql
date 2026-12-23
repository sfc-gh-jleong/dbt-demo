-- Splits each matched commission line between the writing producer and the agency.
{{ config(materialized='table') }}

with

commissions as (

    select * from {{ ref('int_commission_lines__matched_to_policy') }}

),

producers as (

    select * from {{ ref('stg_ams__producers') }}

),

final as (

    select
        commissions.statement_line_id,
        commissions.statement_id,
        commissions.statement_period,
        commissions.statement_date,
        commissions.agency_id,
        commissions.carrier_id,
        commissions.policy_id,
        commissions.lob_code,
        commissions.commission_type_code,
        commissions.producer_id,
        producers.producer_type,
        producers.commission_split_pct,
        commissions.commission_amount as agency_commission_amount,
        {{ to_money('commissions.commission_amount * (1 - producers.commission_split_pct)') }} as producer_commission_amount,
        {{ to_money('commissions.commission_amount * (1 - producers.commission_split_pct)') }} as agency_retained_amount,
        commissions._loaded_at
    from commissions
    inner join producers
        on commissions.producer_id = producers.producer_id
    where commissions.policy_id is not null

)

select * from final
