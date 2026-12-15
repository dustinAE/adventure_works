-- Business satellite: số tiền của từng dòng đơn. Grain = link_order_line_hk.
-- amount_local = quantity × unit_price (theo spec F1, không trừ discount).
-- amount_usd   = round(amount_local / tỷ giá tại ngày đặt, 2), tỷ giá lấy từ bv_fx_rate_range.
select
    b.link_order_line_hk,
    b.order_hk,
    b.line_no,
    b.currency_code,
    b.quantity * b.unit_price                                as amount_local,
    fx.units_per_usd,
    round(b.quantity * b.unit_price / fx.units_per_usd, 2)   as amount_usd
from {{ ref('bridge_order_line') }}      as b
left join {{ ref('bv_fx_rate_range') }}  as fx
    on  b.currency_code = fx.currency_code
    and b.order_date >= fx.valid_from
    and b.order_date <  fx.valid_to
