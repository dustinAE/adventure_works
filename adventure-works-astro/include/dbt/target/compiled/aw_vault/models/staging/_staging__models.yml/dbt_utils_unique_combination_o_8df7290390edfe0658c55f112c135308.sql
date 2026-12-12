





with validation_errors as (

    select
        rate_date, base_currency, quote_currency
    from "lab"."dev_staging"."stg_ref__fx_rates"
    group by rate_date, base_currency, quote_currency
    having count(*) > 1

)

select *
from validation_errors


