-- Business satellite: tính toàn bộ số tiền cho order line.
-- Gộp logic từ bridge_order_line (line_amount) và bsat_order_line_usd (FX) vào 1 chỗ.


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

    -- business rules: tách rõ từng bước tính
    bol.quantity * bol.unit_price                               as gross_amount,
    bol.quantity * bol.unit_price * bol.discount_pct            as discount_amount,
    bol.quantity * bol.unit_price * (1 - bol.discount_pct)      as net_amount,

    -- quy đổi USD
    fx.units_per_usd,
    bol.quantity * bol.unit_price * (1 - bol.discount_pct)
        / fx.units_per_usd                                     as net_amount_usd,

    bol.load_datetime

from "lab"."dev_business_vault"."bridge_order_line"     as bol
inner join "lab"."dev_business_vault"."bv_fx_rate_daily" as fx
    on  bol.order_date    = fx.rate_date
    and bol.currency_code = fx.quote_currency