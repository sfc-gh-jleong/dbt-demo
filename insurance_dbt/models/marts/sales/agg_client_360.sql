-- One row per client: book of business, claims and open balance in one place.
with

clients as (

    select * from {{ ref('dim_client') }}

),

claims as (

    select
        client_id,
        count(*) as claim_count,
        count_if(claim_status = 'Open') as open_claim_count,
        sum(incurred_loss_amount) as incurred_loss_amount
    from {{ ref('fct_claims') }}
    group by client_id

),

receivables as (

    select
        client_id,
        sum(balance_due) as open_balance_due,
        max(days_past_due) as max_days_past_due
    from {{ ref('fct_receivables') }}
    group by client_id

),

final as (

    select
        clients.client_id,
        clients.client_name,
        clients.client_type,
        clients.client_segment,
        clients.region,
        clients.primary_producer_id,
        clients.active_policy_count,
        clients.active_lines_count,
        clients.active_written_premium,
        clients.lifetime_written_premium,
        coalesce(claims.claim_count, 0) as claim_count,
        coalesce(claims.open_claim_count, 0) as open_claim_count,
        coalesce(claims.incurred_loss_amount, 0) as incurred_loss_amount,
        coalesce(receivables.open_balance_due, 0) as open_balance_due,
        coalesce(receivables.max_days_past_due, 0) as max_days_past_due
    from clients
    left join claims
        on clients.client_id = claims.client_id
    left join receivables
        on clients.client_id = receivables.client_id

)

select * from final
