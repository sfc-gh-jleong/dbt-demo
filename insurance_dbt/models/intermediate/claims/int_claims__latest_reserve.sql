-- The current (latest) case reserve on each claim, plus the initial reserve for development analysis.
with

reserves as (

    select * from {{ ref('stg_claims__claim_reserves') }}

),

final as (

    select
        claim_id,
        reserve_date as latest_reserve_date,
        reserve_type as latest_reserve_type,
        reserve_amount as outstanding_reserve_amount,
        first_value(reserve_amount) over (
            partition by claim_id order by reserve_date, reserve_id
        ) as initial_reserve_amount
    from reserves
    qualify row_number() over (partition by claim_id order by reserve_date desc, reserve_id desc) = 1

)

select * from final
