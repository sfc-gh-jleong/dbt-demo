-- One row per line of business with typical rates and carrier availability.
with

lines_of_business as (

    select * from {{ ref('stg_ref__lines_of_business') }}

),

products as (

    select * from {{ ref('stg_carrier__products') }}

),

carrier_counts as (

    select lob_code, count(distinct carrier_id) as carrier_count
    from products
    group by lob_code

),

final as (

    select
        lines_of_business.lob_code::varchar as lob_code,
        lines_of_business.lob_name::varchar as lob_name,
        lines_of_business.lob_category::varchar as lob_category,
        lines_of_business.nb_base_commission_rate::number(6, 4) as nb_base_commission_rate,
        lines_of_business.rn_base_commission_rate::number(6, 4) as rn_base_commission_rate,
        lines_of_business.avg_annual_premium::number(18, 2) as avg_annual_premium,
        coalesce(carrier_counts.carrier_count, 0)::int as carrier_count
    from lines_of_business
    left join carrier_counts
        on lines_of_business.lob_code = carrier_counts.lob_code

)

select * from final
