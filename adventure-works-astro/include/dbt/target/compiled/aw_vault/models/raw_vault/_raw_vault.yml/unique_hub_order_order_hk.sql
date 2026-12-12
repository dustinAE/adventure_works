
    
    

select
    order_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_order"
where order_hk is not null
group by order_hk
having count(*) > 1


