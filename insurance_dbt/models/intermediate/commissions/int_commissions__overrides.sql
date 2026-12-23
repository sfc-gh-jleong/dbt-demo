-- Manager overrides: each producer's manager earns override_rate x agency commission on the
-- business their direct reports write.
with

splits as (

    select * from {{ ref('int_commissions__producer_splits') }}

),

hierarchy as (

    select * from {{ ref('int_producers__hierarchy_flattened') }}

),

final as (

    select
        splits.statement_line_id,
        hierarchy.manager_producer_id as override_producer_id,
        splits.producer_id as writing_producer_id,
        splits.agency_id,
        splits.carrier_id,
        splits.statement_period,
        splits.statement_date,
        splits.agency_commission_amount,
        hierarchy.override_rate,
        {{ to_money('splits.agency_commission_amount * hierarchy.override_rate') }} as override_commission_amount,
        splits._loaded_at
    from splits
    inner join hierarchy
        on splits.producer_id = hierarchy.producer_id
    where hierarchy.manager_producer_id is not null

)

select * from final
