-- F4 Fact: return tickets. Grain: 1 dòng / ticket, trạng thái hiện tại.
-- refund_amount_usd: chỉ khi status = 'refunded', quy đổi theo tỷ giá NGÀY HOÀN (updated_at),
-- không phải ngày nạp (load_datetime thường là sáng hôm sau ⇒ lệch 1 ngày tỷ giá).
with returns as (
    select
        br.*,
        cast(br.updated_at as date) as refund_date
    from {{ ref('bridge_return_order_product') }} as br
)

select
    hrt.return_ticket_hk,
    hrt.ticket_id,
    r.order_hk,
    r.product_hk,                                                -- khoá gốc theo nguồn (khớp hub)
    coalesce(map.product_hk, r.product_hk) as master_product_hk,  -- sản phẩm đã gộp mã (khớp dim)
    r.quantity,
    r.reason,
    r.status,
    r.currency_code,
    r.refund_amount,
    r.refund_date,
    case when r.status = 'refunded'
         then round(r.refund_amount / fx.units_per_usd, 2)
    end as refund_amount_usd,
    r.load_datetime
from returns                                  as r
inner join {{ ref('hub_return_ticket') }}     as hrt
    on r.return_ticket_hk = hrt.return_ticket_hk
left join {{ ref('bv_fx_rate_range') }}       as fx      -- dạng khoảng, có sẵn dòng USD = 1
    on  r.currency_code = fx.currency_code
    and r.refund_date  >= fx.valid_from
    and r.refund_date  <  fx.valid_to
left join {{ ref('bv_product_same_as') }} as map
    on r.product_hk = map.original_product_hk
