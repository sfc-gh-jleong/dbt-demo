with

source as (

    select * from {{ source('billing', 'invoice_lines') }}

),

renamed as (

    select
        invoice_line_id,
        invoice_id,
        line_type,
        line_amount,
        _loaded_at
    from source

)

select * from renamed
