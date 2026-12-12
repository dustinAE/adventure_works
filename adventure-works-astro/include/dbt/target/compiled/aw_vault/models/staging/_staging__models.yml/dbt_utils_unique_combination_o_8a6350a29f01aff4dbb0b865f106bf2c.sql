





with validation_errors as (

    select
        old_sku, new_sku, effective_date
    from "lab"."dev_staging"."stg_erp__sku_changes"
    group by old_sku, new_sku, effective_date
    having count(*) > 1

)

select *
from validation_errors


