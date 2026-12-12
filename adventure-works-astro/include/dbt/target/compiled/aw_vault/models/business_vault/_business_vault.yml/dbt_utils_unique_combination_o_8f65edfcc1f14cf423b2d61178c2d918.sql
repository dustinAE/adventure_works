





with validation_errors as (

    select
        order_hk, as_of_date
    from "lab"."dev_business_vault"."pit_order"
    group by order_hk, as_of_date
    having count(*) > 1

)

select *
from validation_errors


