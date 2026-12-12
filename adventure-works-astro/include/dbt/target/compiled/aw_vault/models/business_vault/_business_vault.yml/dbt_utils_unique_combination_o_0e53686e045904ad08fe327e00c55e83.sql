





with validation_errors as (

    select
        customer_hk, as_of_date
    from "lab"."dev_business_vault"."pit_customer"
    group by customer_hk, as_of_date
    having count(*) > 1

)

select *
from validation_errors


