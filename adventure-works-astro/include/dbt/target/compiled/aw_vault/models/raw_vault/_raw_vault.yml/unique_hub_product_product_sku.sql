
    
    

select
    product_sku as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_product"
where product_sku is not null
group by product_sku
having count(*) > 1


