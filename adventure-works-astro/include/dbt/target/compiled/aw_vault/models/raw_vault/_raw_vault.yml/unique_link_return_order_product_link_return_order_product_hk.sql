
    
    

select
    link_return_order_product_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."link_return_order_product"
where link_return_order_product_hk is not null
group by link_return_order_product_hk
having count(*) > 1


