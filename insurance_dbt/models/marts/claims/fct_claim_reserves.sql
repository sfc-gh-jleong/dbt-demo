-- Claim reserve postings with claim context.
with

reserves as (

    select * from {{ ref('stg_claims__claim_reserves') }}

),

claims as (

    select * from {{ ref('int_claims__enriched') }}

),

final as (

    select
        reserves.reserve_id,
        reserves.claim_id,
        claims.agency_id,
        claims.carrier_id,
        claims.lob_code,
        reserves.reserve_date,
        reserves.reserve_type,
        reserves.reserve_amount
    from reserves
    inner join claims
        on reserves.claim_id = claims.claim_id

)

select * from final
