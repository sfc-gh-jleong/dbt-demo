-- Calendar dimension spanning the full policy history through one year ahead.
with

policies as (

    select min(effective_date) as first_policy_date
    from {{ ref('stg_ams__policies') }}

),

spine as (

    select
        dateadd(
            day,
            row_number() over (order by seq4()) - 1,
            date_trunc('year', dateadd(year, -1, policies.first_policy_date))
        )::date as date_day
    from policies
    cross join table(generator(rowcount => 5000))

),

final as (

    select
        date_day,
        date_trunc('month', date_day)::date as month_start_date,
        date_trunc('quarter', date_day)::date as quarter_start_date,
        year(date_day)::int as year_number,
        quarter(date_day)::int as quarter_number,
        month(date_day)::int as month_number,
        monthname(date_day)::varchar as month_name,
        dayofweekiso(date_day)::int as day_of_week_number,
        dayname(date_day)::varchar as day_name,
        dayofweekiso(date_day) in (6, 7) as is_weekend,
        date_day = last_day(date_day) as is_month_end
    from spine
    where date_day <= dateadd(year, 1, current_date())

)

select * from final
