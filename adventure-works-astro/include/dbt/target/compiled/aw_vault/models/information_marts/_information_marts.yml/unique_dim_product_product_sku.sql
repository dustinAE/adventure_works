
    
    

select
    product_sku as unique_field,
    count(*) as n_records

from "lab"."dev_information_marts"."dim_product"
where product_sku is not null
group by product_sku
having count(*) > 1


