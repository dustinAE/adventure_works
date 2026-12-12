
    
    

select
    link_shipment_event_hk as unique_field,
    count(*) as n_records

from "lab"."dev_information_marts"."fct_shipments"
where link_shipment_event_hk is not null
group by link_shipment_event_hk
having count(*) > 1


