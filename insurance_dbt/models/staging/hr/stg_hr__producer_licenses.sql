with

source as (

    select * from {{ source('hr', 'producer_licenses') }}

),

renamed as (

    select
        license_id,
        producer_id,
        state_code,
        license_number,
        license_type,
        line_of_authority,
        original_issue_date,
        expiration_date,
        license_status,
        _loaded_at
    from source

)

select * from renamed
