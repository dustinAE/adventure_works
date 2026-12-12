





with validation_errors as (

    select
        rate_date, base_currency, quote_currency
    from "lab"."dev_business_vault"."bv_fx_rate_daily"
    group by rate_date, base_currency, quote_currency
    having count(*) > 1

)

select *
from validation_errors


