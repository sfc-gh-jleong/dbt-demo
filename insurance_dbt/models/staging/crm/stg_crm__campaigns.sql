with

source as (

    select * from {{ source('crm', 'campaigns') }}

),

renamed as (

    select
        campaign_id,
        campaign_name,
        channel,
        start_date,
        end_date,
        budget_amount,
        _loaded_at
    from source

)

select * from renamed
