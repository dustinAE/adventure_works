





with validation_errors as (

    select
        product_hk, as_of_date
    from "lab"."dev_business_vault"."pit_product"
    group by product_hk, as_of_date
    having count(*) > 1

)

select *
from validation_errors


