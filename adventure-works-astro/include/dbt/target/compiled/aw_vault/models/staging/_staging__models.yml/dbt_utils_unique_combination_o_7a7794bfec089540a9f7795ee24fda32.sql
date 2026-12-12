





with validation_errors as (

    select
        customer_code, address_type, _extract_date
    from "lab"."dev_staging"."stg_crm__customer_addresses"
    group by customer_code, address_type, _extract_date
    having count(*) > 1

)

select *
from validation_errors


