-- F1: 1 dòng / dòng đơn của cả 2 kênh. Khung = bridge; mỗi cột còn lại lấy từ đúng 1 bsat.
select
    ho.order_number,
    b.line_no,
    b.channel,
    b.order_date,
    pty.customer_code,
    pty.reseller_code,
    ter.territory_code,
    prd.product_key,
    b.quantity,
    b.unit_price,
    b.currency_code,
    amt.amount_local,
    amt.amount_usd,
    coalesce(sts.is_cancelled, false)   as is_cancelled   -- đơn reseller không có status ⇒ false
from {{ ref('bridge_order_line') }}            as b
inner join {{ ref('hub_order') }}              as ho  on b.order_hk = ho.order_hk
left join {{ ref('bsat_order_party') }}        as pty on b.order_hk = pty.order_hk
left join {{ ref('bsat_order_territory') }}    as ter on b.order_hk = ter.order_hk
left join {{ ref('bsat_order_status') }}       as sts on b.order_hk = sts.order_hk
left join {{ ref('bsat_order_line_amount') }}  as amt on b.link_order_line_hk = amt.link_order_line_hk
left join {{ ref('bv_product_same_as') }}       as map on b.product_hk  = map.original_product_hk
left join {{ ref('bv_sat_product_resolved') }} as prd on map.product_hk = prd.original_product_hk




