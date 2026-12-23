-- One row per carrier product.
with

products as (

    select * from {{ ref('stg_carrier__products') }}

),

carriers as (

    select * from {{ ref('stg_carrier__carriers') }}

),

lines_of_business as (

    select * from {{ ref('stg_ref__lines_of_business') }}

),

final as (

    select
        products.product_id,
        products.product_name,
        products.carrier_id,
        carriers.carrier_name,
        products.lob_code,
        lines_of_business.lob_name,
        lines_of_business.lob_category,
        products.is_admitted
    from products
    left join carriers
        on products.carrier_id = carriers.carrier_id
    left join lines_of_business
        on products.lob_code = lines_of_business.lob_code

)

select * from final
