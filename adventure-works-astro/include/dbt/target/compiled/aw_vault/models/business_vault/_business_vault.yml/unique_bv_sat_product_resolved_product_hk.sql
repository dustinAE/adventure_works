
    
    

select
    product_hk as unique_field,
    count(*) as n_records

from "lab"."dev_business_vault"."bv_sat_product_resolved"
where product_hk is not null
group by product_hk
having count(*) > 1


