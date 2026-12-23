with

source as (

    select * from {{ source('ams', 'producers') }}

),

renamed as (

    select
        producer_id,
        employee_id,
        branch_id,
        producer_code,
        first_name,
        last_name,
        first_name || ' ' || last_name as producer_name,
        producer_type,
        commission_split_pct,
        hire_date,
        termination_date,
        producer_status,
        producer_status = 'Active' as is_active,
        _updated_at as updated_at,
        _loaded_at
    from source

)

select * from renamed
