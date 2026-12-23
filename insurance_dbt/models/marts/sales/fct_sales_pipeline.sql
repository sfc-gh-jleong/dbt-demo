-- One row per sales opportunity with attribution and activity.
with

opportunities as (

    select * from {{ ref('int_opportunities__enriched') }}

),

final as (

    select
        opportunity_id,
        opportunity_type,
        lead_id,
        client_id,
        producer_id,
        lob_code,
        stage,
        is_closed,
        is_won,
        estimated_premium,
        lead_source,
        campaign_id,
        campaign_name,
        campaign_channel,
        activity_count,
        quotes_sent_count,
        created_at,
        closed_at,
        date_trunc('month', created_at)::date as created_month,
        days_open
    from opportunities

)

select * from final
