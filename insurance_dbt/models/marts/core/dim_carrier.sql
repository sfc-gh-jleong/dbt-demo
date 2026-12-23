-- One row per carrier with tier, bonus rate and product footprint.
with

carriers as (

    select * from {{ ref('stg_carrier__carriers') }}

),

tiers as (

    select * from {{ ref('stg_ref__carrier_tiers') }}

),

products as (

    select * from {{ ref('stg_carrier__products') }}

),

product_summary as (

    select
        carrier_id,
        count(*) as product_count,
        listagg(distinct lob_code, ', ') within group (order by lob_code) as lob_codes
    from products
    group by carrier_id

),

final as (

    select
        carriers.carrier_id::int as carrier_id,
        carriers.carrier_name::varchar as carrier_name,
        carriers.am_best_rating::varchar as am_best_rating,
        carriers.tier_code::varchar as tier_code,
        tiers.tier_name::varchar as tier_name,
        tiers.contingent_bonus_rate::number(6, 4) as contingent_bonus_rate,
        carriers.hq_state_code::varchar as hq_state_code,
        carriers.naic_code::varchar as naic_code,
        carriers.is_active::boolean as is_active,
        coalesce(product_summary.product_count, 0)::int as product_count,
        product_summary.lob_codes::varchar as lob_codes
    from carriers
    left join tiers
        on carriers.tier_code = tiers.tier_code
    left join product_summary
        on carriers.carrier_id = product_summary.carrier_id

)

select * from final
