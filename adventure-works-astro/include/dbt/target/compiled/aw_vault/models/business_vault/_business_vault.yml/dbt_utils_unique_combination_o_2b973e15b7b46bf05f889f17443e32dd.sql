





with validation_errors as (

    select
        reseller_hk, as_of_date
    from "lab"."dev_business_vault"."pit_reseller"
    group by reseller_hk, as_of_date
    having count(*) > 1

)

select *
from validation_errors


