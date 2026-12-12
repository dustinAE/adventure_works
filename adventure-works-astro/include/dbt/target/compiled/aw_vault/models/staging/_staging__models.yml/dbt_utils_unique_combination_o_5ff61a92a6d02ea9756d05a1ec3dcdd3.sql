





with validation_errors as (

    select
        customer_code, _extract_date
    from "lab"."dev_staging"."stg_crm__customers"
    group by customer_code, _extract_date
    having count(*) > 1

)

select *
from validation_errors


