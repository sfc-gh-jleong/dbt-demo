with

source as (

    select * from {{ source('carrier', 'commission_statements') }}

),

renamed as (

    select
        statement_id,
        carrier_id,
        agency_id,
        statement_reference,
        statement_period,
        statement_date,
        line_count,
        _loaded_at
    from source

)

select * from renamed
