
    
    

with child as (
    select link_shipment_event_hk as from_field
    from "lab"."dev_business_vault"."bridge_order_shipment"
    where link_shipment_event_hk is not null
),

parent as (
    select link_shipment_event_hk as to_field
    from "lab"."dev_raw_vault"."nh_link_shipment_event"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


