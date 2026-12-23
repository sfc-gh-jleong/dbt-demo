-- Calendar-year loss ratio by carrier and line: incurred losses / earned premium.
with

earned as (

    select
        year(month_start) as calendar_year,
        carrier_id,
        lob_code,
        sum(earned_premium) as earned_premium
    from {{ ref('fct_policy_snapshot_monthly') }}
    group by 1, 2, 3

),

incurred as (

    select
        loss_year as calendar_year,
        carrier_id,
        lob_code,
        count(*) as claim_count,
        sum(incurred_loss_amount) as incurred_loss_amount
    from {{ ref('fct_claims') }}
    group by 1, 2, 3

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key(['earned.calendar_year', 'earned.carrier_id', 'earned.lob_code']) }} as loss_ratio_key,
        earned.calendar_year,
        earned.carrier_id,
        earned.lob_code,
        earned.earned_premium,
        coalesce(incurred.claim_count, 0) as claim_count,
        coalesce(incurred.incurred_loss_amount, 0) as incurred_loss_amount,
        {{ safe_divide('coalesce(incurred.incurred_loss_amount, 0)', 'earned.earned_premium') }} as loss_ratio
    from earned
    left join incurred
        on earned.calendar_year = incurred.calendar_year
        and earned.carrier_id = incurred.carrier_id
        and earned.lob_code = incurred.lob_code

)

select * from final
