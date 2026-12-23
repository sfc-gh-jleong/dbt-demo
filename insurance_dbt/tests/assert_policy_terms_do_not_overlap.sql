-- A renewal term must start on or after the prior term's expiration.
with

terms as (

    select
        policy_family_number,
        term_number,
        expiration_date,
        lead(effective_date) over (partition by policy_family_number order by term_number) as next_effective_date
    from {{ ref('dim_policy') }}

)

select *
from terms
where next_effective_date < expiration_date
