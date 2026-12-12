-- Sau khi gap-fill, không được còn NULL. NULL ở đây → division by zero khi quy đổi USD.
select
    rate_date,
    base_currency,
    quote_currency
from "lab"."dev_business_vault"."bv_fx_rate_daily"
where units_per_usd is null