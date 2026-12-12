-- Bridge: gộp order line từ shop + reseller thành 1 bảng thống nhất.
-- Downstream chỉ cần SELECT từ đây, không cần biết kênh bán nào.

with shop_lines as (
    select
        lol.link_order_line_hk,
        lol.order_hk,
        lol.product_hk,
        'shop'                                  as channel,
        cast(os.order_ts as date)               as order_date,
        sol.quantity,
        sol.unit_price,
        0                                       as discount_pct,
        os.currency_code,
        sol.load_datetime
    from "lab"."dev_raw_vault"."link_order_line"          as lol
    inner join "lab"."dev_raw_vault"."sat_order_line_shop" as sol
        on  lol.link_order_line_hk = sol.link_order_line_hk
    inner join "lab"."dev_raw_vault"."sat_order_shop"     as os
        on  lol.order_hk = os.order_hk
        and os.load_datetime = (
            select max(os2.load_datetime)
            from "lab"."dev_raw_vault"."sat_order_shop" as os2
            where os2.order_hk = os.order_hk
              and os2.load_datetime <= sol.load_datetime
        )
    where sol.load_datetime = (
        select max(sol2.load_datetime)
        from "lab"."dev_raw_vault"."sat_order_line_shop" as sol2
        where sol2.link_order_line_hk = sol.link_order_line_hk
    )
),

reseller_lines as (
    select
        lol.link_order_line_hk,
        lol.order_hk,
        lol.product_hk,
        'reseller'                              as channel,
        sor.order_date,
        sor.quantity,
        sor.unit_price,
        sor.discount_pct,
        sor.currency_code,
        sor.load_datetime
    from "lab"."dev_raw_vault"."link_order_line"              as lol
    inner join "lab"."dev_raw_vault"."sat_order_line_reseller" as sor
        on  lol.link_order_line_hk = sor.link_order_line_hk
    where sor.load_datetime = (
        select max(sor2.load_datetime)
        from "lab"."dev_raw_vault"."sat_order_line_reseller" as sor2
        where sor2.link_order_line_hk = sor.link_order_line_hk
    )
),

unioned as (
    select * from shop_lines
    union all
    select * from reseller_lines
)

select
    link_order_line_hk,
    order_hk,
    product_hk,
    channel,
    order_date,
    quantity,
    unit_price,
    discount_pct,
    currency_code,
    quantity * unit_price * (1 - discount_pct)  as line_amount,
    load_datetime
from unioned