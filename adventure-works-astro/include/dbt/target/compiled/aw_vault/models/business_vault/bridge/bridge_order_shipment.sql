with orders as (
    select order_hk
    from "lab"."dev_raw_vault"."hub_order"
), shipments_event as (
    select *
    from "lab"."dev_raw_vault"."nh_link_shipment_event"
)
select 
    o.order_hk,
    se.link_shipment_event_hk,
    se.event_id,
    se.event_type,
    se.event_ts,
    se.warehouse_code, 
    se.carrier
from orders as o
join shipments_event as se
    on o.order_hk = se.order_hk