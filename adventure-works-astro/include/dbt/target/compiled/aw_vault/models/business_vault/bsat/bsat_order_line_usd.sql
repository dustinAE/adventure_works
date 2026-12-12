-- Business satellite: apply FX rate để quy đổi revenue về USD.

select
    bol.link_order_line_hk,
    bol.order_hk,
    bol.product_hk,
    bol.channel,
    bol.order_date,
    bol.quantity,
    bol.unit_price,
    bol.discount_pct,
    bol.currency_code,
    bol.line_amount,
    fx.units_per_usd,
    bol.line_amount / fx.units_per_usd      as line_amount_usd,
    bol.load_datetime
from "lab"."dev_business_vault"."bridge_order_line"     as bol
inner join "lab"."dev_business_vault"."bv_fx_rate_daily" as fx
    on  bol.order_date      = fx.rate_date
    and bol.currency_code   = fx.quote_currency