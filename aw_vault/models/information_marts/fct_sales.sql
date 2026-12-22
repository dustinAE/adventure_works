-- Fact: order line sales.
-- Grain: 1 row per order line.
-- Nguồn: bv_sat_order_line_amount + hub_order + link_order_reseller.

select
    bol.link_order_line_hk,
    ho.order_number,
    bol.order_hk,
    {# bol.product_hk, #}
    coalesce(map.product_hk, bol.product_hk) as product_hk,
    bol.order_date                          as order_date,
    cast(bol.order_date as date)            as calendar_date,
    bol.channel,
    lor.reseller_hk,
    bol.quantity,
    bol.unit_price,
    bol.discount_pct,
    bol.currency_code,
    bol.gross_amount,
    bol.discount_amount,
    bol.net_amount,
    bol.units_per_usd,
    bol.net_amount_usd
from {{ ref('bv_sat_order_line_amount') }}  as bol
inner join {{ ref('hub_order') }}           as ho
    on bol.order_hk = ho.order_hk
left join {{ ref('link_order_reseller') }}  as lor
    on bol.order_hk = lor.order_hk
left join {{ ref('bv_product_same_as') }} map
    on bol.product_hk  = map.original_product_hk