-- Opportunities with lead source, campaign attribution and sales activity.
with

opportunities as (

    select * from {{ ref('stg_crm__opportunities') }}

),

leads as (

    select * from {{ ref('stg_crm__leads') }}

),

campaigns as (

    select * from {{ ref('stg_crm__campaigns') }}

),

activities as (

    select * from {{ ref('stg_crm__activities') }}

),

activity_summary as (

    select
        opportunity_id,
        count(*) as activity_count,
        count_if(activity_type = 'Quote Sent') as quotes_sent_count,
        max(activity_at) as last_activity_at
    from activities
    group by opportunity_id

),

final as (

    select
        opportunities.opportunity_id,
        opportunities.lead_id,
        coalesce(opportunities.client_id, leads.converted_client_id) as client_id,
        opportunities.producer_id,
        opportunities.lob_code,
        opportunities.stage,
        opportunities.is_closed,
        opportunities.is_won,
        opportunities.estimated_premium,
        opportunities.created_at,
        opportunities.closed_at,
        iff(opportunities.lead_id is null, 'Cross-sell', 'New prospect') as opportunity_type,
        leads.lead_source,
        leads.campaign_id,
        campaigns.campaign_name,
        campaigns.channel as campaign_channel,
        coalesce(activity_summary.activity_count, 0) as activity_count,
        coalesce(activity_summary.quotes_sent_count, 0) as quotes_sent_count,
        activity_summary.last_activity_at,
        datediff(day, opportunities.created_at, coalesce(opportunities.closed_at, current_timestamp())) as days_open
    from opportunities
    left join leads
        on opportunities.lead_id = leads.lead_id
    left join campaigns
        on leads.campaign_id = campaigns.campaign_id
    left join activity_summary
        on opportunities.opportunity_id = activity_summary.opportunity_id

)

select * from final
