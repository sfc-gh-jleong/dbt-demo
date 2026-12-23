with

source as (

    select * from {{ source('ams', 'coverages') }}

),

renamed as (

    select
        coverage_id,
        policy_id,
        coverage_code,
        coverage_name,
        limit_amount,
        deductible_amount,
        coverage_premium,
        _loaded_at
    from source

)

select * from renamed
