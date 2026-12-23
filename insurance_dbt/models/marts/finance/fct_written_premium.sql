-- Written premium by month, agency, producer, carrier, line and business type (public, contracted).
with

transactions as (

    select * from {{ ref('int_policy_transactions__signed_premium') }}

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key([
            'transaction_month', 'agency_id', 'producer_id', 'carrier_id',
            'lob_code', 'business_type', 'commission_type_code'
        ]) }}::varchar as written_premium_key,
        transaction_month::date as transaction_month,
        agency_id::int as agency_id,
        producer_id::int as producer_id,
        carrier_id::int as carrier_id,
        lob_code::varchar as lob_code,
        business_type::varchar as business_type,
        commission_type_code::varchar as commission_type_code,
        count(*)::int as transaction_count,
        count_if(is_inception)::int as policies_written_count,
        {{ to_money('sum(written_premium)') }} as written_premium
    from transactions
    group by transaction_month, agency_id, producer_id, carrier_id, lob_code, business_type, commission_type_code

)

select * from final
