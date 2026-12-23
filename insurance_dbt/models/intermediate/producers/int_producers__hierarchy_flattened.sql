-- Producer -> manager -> senior manager, with the override rate paid to the direct manager.
with

producers as (

    select * from {{ ref('stg_ams__producers') }}

),

hierarchy as (

    select * from {{ ref('stg_hr__producer_hierarchy') }}

),

final as (

    select
        producers.producer_id,
        manager.manager_producer_id,
        manager.override_rate,
        senior.manager_producer_id as senior_manager_producer_id,
        case
            when manager.manager_producer_id is null then 1
            when senior.manager_producer_id is null then 2
            else 3
        end as hierarchy_level
    from producers
    left join hierarchy as manager
        on producers.producer_id = manager.producer_id
    left join hierarchy as senior
        on manager.manager_producer_id = senior.producer_id

)

select * from final
