-- Fact: shipment events.
-- Grain: 1 row per shipment event.
-- Nguồn: bridge_order_shipment.

select
    bos.link_shipment_event_hk,
    ho.order_number,
    bos.order_hk,
    bos.event_id,
    bos.event_type,
    bos.event_ts,
    cast(bos.event_ts as date)              as event_date,
    bos.warehouse_code,
    bos.carrier
from "lab"."dev_business_vault"."bridge_order_shipment"     as bos
inner join "lab"."dev_raw_vault"."hub_order"           as ho
    on bos.order_hk = ho.order_hk