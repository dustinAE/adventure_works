
    
    

select
    product_category_key as unique_field,
    count(*) as n_records

from "lab"."dev_staging"."stg_erp__product_categories"
where product_category_key is not null
group by product_category_key
having count(*) > 1


