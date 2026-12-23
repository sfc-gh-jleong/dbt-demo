with

source as (

    select * from {{ source('claims', 'claims') }}

),

renamed as (

    select
        claim_id,
        claim_number,
        policy_id,
        adjuster_id,
        loss_date,
        reported_date,
        datediff(day, loss_date, reported_date) as report_lag_days,
        loss_cause,
        claim_status,
        closed_date,
        _updated_at as updated_at,
        _loaded_at
    from source

)

select * from renamed
