-- Policy retention by expiration month, agency and line. Pending renewals are excluded from the rate.
with

renewals as (

    select * from {{ ref('fct_renewals') }}
    where renewal_outcome != 'Cancelled'

),

final as (

    select
        {{ dbt_utils.generate_surrogate_key(['expiration_month', 'agency_id', 'lob_code']) }} as retention_key,
        expiration_month,
        agency_id,
        lob_code,
        count(*) as expiring_policy_count,
        count_if(renewal_outcome = 'Renewed') as renewed_policy_count,
        count_if(renewal_outcome = 'Lapsed') as lapsed_policy_count,
        count_if(renewal_outcome = 'Pending') as pending_policy_count,
        {{ safe_divide("count_if(renewal_outcome = 'Renewed')", "count_if(renewal_outcome in ('Renewed', 'Lapsed'))") }}
            as retention_rate
    from renewals
    group by expiration_month, agency_id, lob_code

)

select * from final
