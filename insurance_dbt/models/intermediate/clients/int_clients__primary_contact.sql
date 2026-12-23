-- One row per client with their contact methods pivoted into columns.
with

contacts as (

    select * from {{ ref('stg_ams__client_contacts') }}

),

final as (

    select
        client_id,
        max(iff(contact_type = 'Email', contact_value, null)) as contact_email,
        max(iff(contact_type = 'Phone', contact_value, null)) as contact_phone,
        max(iff(contact_type = 'Mobile', contact_value, null)) as contact_mobile,
        count(*) as contact_method_count
    from contacts
    group by client_id

)

select * from final
