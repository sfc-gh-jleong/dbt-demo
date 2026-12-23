with

source as (

    select * from {{ source('carrier', 'commission_statement_lines') }}

),

renamed as (

    select
        statement_line_id,
        statement_id,
        policy_number as raw_policy_number,
        {{ normalize_policy_number('policy_number') }} as policy_number,
        carrier_transaction_ref,
        commission_type_code,
        transaction_effective_date,
        written_premium,
        commission_rate,
        commission_amount,
        -- one carrier's feed sends 'US$' instead of the ISO code
        iff(upper(trim(currency_code)) = 'US$', 'USD', upper(trim(currency_code))) as currency_code,
        _loaded_at
    from source

)

select * from renamed
