-- Book-of-business metrics per master client (duplicates rolled up to their master).
with

clients as (

    select * from {{ ref('int_clients__deduplicated') }}

),

policies as (

    select * from {{ ref('stg_ams__policies') }}

),

final as (

    select
        clients.master_client_id as client_id,
        min(policies.effective_date) as first_policy_date,
        max(policies.expiration_date) as latest_expiration_date,
        count(distinct policies.policy_family_number) as policy_family_count,
        count(distinct iff(policies.policy_status = 'Active', policies.policy_id, null)) as active_policy_count,
        count(distinct iff(policies.policy_status = 'Active', policies.lob_code, null)) as active_lines_count,
        sum(iff(policies.policy_status = 'Active', policies.written_premium, 0)) as active_written_premium,
        sum(policies.written_premium) as lifetime_written_premium
    from clients
    inner join policies
        on clients.client_id = policies.client_id
    group by clients.master_client_id

)

select * from final
