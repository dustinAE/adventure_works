


-- F3: accumulating snapshot, 1 dòng / đơn có trong F1.
with orders as (
    select distinct
        b.order_hk,
        ho.order_number,
        b.channel,
        b.order_date
    from {{ ref('bridge_order_line') }} as b
    inner join {{ ref('hub_order') }}   as ho on b.order_hk = ho.order_hk
),

events as (
    select distinct order_hk, event_id, event_type, event_ts
    from {{ ref('bridge_order_shipment') }}
    where event_id is not null
)

select 
     o.order_number,
    o.channel,
    o.order_date,
    min(case when e.event_type = 'picked'    then e.event_ts end) as picked_at,
    min(case when e.event_type = 'shipped'   then e.event_ts end) as shipped_at,
    min(case when e.event_type = 'delivered' then e.event_ts end) as delivered_at
from orders as o
left join events as e on o.order_hk = e.order_hk
group by o.order_number, o.channel, o.order_date




































