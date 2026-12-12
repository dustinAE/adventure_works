
    
    

select
    product_subcategory_key as unique_field,
    count(*) as n_records

from "lab"."dev_staging"."stg_erp__product_subcategories"
where product_subcategory_key is not null
group by product_subcategory_key
having count(*) > 1


