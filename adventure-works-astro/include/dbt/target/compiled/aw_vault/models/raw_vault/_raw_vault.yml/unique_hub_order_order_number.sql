
    
    

select
    order_number as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_order"
where order_number is not null
group by order_number
having count(*) > 1


