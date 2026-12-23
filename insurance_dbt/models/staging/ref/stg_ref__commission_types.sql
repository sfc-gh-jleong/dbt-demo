with

source as (

    select * from {{ source('ref', 'commission_types') }}

),

renamed as (

    select
        commission_type_code,
        commission_type_name,
        is_override,
        is_chargeback,
        _loaded_at
    from source

)

select * from renamed
