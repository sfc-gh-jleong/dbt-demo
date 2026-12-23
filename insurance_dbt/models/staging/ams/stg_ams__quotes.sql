with

source as (

    select * from {{ source('ams', 'quotes') }}

),

renamed as (

    select
        quote_id,
        client_id,
        producer_id,
        carrier_id,
        lob_code,
        quoted_premium,
        quote_date,
        quote_status,
        quote_status = 'Bound' as is_bound,
        bound_policy_id,
        created_at,
        _loaded_at
    from source

)

select * from renamed
