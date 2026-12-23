-- Month-end book of business: policies in force and earned premium by agency, carrier and line.
with

in_force as (

    select * from {{ ref('int_policies__monthly_in_force') }}

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key(['month_start', 'agency_id', 'carrier_id', 'lob_code']) }} as snapshot_key,
        month_start,
        agency_id,
        carrier_id,
        lob_code,
        lob_category,
        count(distinct policy_id) as policies_in_force_count,
        sum(monthly_earned_premium) as earned_premium
    from in_force
    group by month_start, agency_id, carrier_id, lob_code, lob_category

)

select * from final
