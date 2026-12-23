-- Policy terms with the attributes almost every downstream model needs (agency, line, product).
-- Materialized as a table: it is the most re-used node in the DAG.
{{ config(materialized='table') }}

with

policies as (

    select * from {{ ref('stg_ams__policies') }}

),

products as (

    select * from {{ ref('stg_carrier__products') }}

),

lines_of_business as (

    select * from {{ ref('stg_ref__lines_of_business') }}

),

producers as (

    select * from {{ ref('stg_ams__producers') }}

),

branches as (

    select * from {{ ref('stg_ams__branches') }}

),

final as (

    select
        policies.policy_id,
        policies.policy_number,
        policies.policy_family_number,
        policies.term_number,
        policies.prior_policy_id,
        policies.business_type,
        policies.client_id,
        policies.producer_id,
        producers.branch_id,
        branches.agency_id,
        policies.carrier_id,
        policies.product_id,
        products.product_name,
        policies.lob_code,
        lines_of_business.lob_name,
        lines_of_business.lob_category,
        policies.state_code,
        policies.effective_date,
        policies.expiration_date,
        policies.term_months,
        policies.written_premium,
        policies.policy_status,
        policies.cancel_date,
        policies.payment_plan_code,
        policies.created_at,
        policies.updated_at
    from policies
    left join products
        on policies.product_id = products.product_id
    left join lines_of_business
        on policies.lob_code = lines_of_business.lob_code
    left join producers
        on policies.producer_id = producers.producer_id
    left join branches
        on producers.branch_id = branches.branch_id

)

select * from final
