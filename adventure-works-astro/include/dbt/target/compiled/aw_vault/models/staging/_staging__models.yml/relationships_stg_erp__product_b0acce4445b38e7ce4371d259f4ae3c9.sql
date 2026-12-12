
    
    

with child as (
    select product_category_key as from_field
    from "lab"."dev_staging"."stg_erp__product_subcategories"
    where product_category_key is not null
),

parent as (
    select product_category_key as to_field
    from "lab"."dev_staging"."stg_erp__product_categories"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


