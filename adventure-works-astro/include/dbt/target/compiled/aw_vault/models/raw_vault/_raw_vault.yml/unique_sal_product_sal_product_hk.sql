
    
    

select
    sal_product_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."sal_product"
where sal_product_hk is not null
group by sal_product_hk
having count(*) > 1


