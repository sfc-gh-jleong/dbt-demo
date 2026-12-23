with

source as (

    select * from {{ source('ams', 'policies') }}

),

renamed as (

    select
        policy_id,
        policy_number,
        split_part(policy_number, '-', 1) as policy_family_number,
        client_id,
        producer_id,
        carrier_id,
        product_id,
        lob_code,
        state_code,
        term_number,
        prior_policy_id,
        iff(term_number = 1, 'NB', 'RN') as business_type,
        effective_date,
        expiration_date,
        term_months,
        written_premium,
        policy_status,
        cancel_date,
        payment_plan_code,
        created_at,
        _updated_at as updated_at,
        _loaded_at
    from source

)

select * from renamed
