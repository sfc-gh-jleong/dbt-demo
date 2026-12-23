with

source as (

    select * from {{ source('hr', 'employees') }}

),

renamed as (

    select
        employee_id,
        first_name,
        last_name,
        work_email,
        job_title,
        department,
        manager_employee_id,
        hire_date,
        termination_date,
        _loaded_at
    from source

)

select * from renamed
