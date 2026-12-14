-- Fact: return tickets.
-- Grain: 1 row per return ticket.
-- Nguồn: bridge_return_order_product + hub_return_ticket + FX rate.

select
    hrt.return_ticket_hk,
    hrt.ticket_id,
    br.order_hk,
    br.product_hk,
    br.quantity,
    br.reason,
    br.status,
    br.currency_code,
    br.refund_amount,
    case when br.status = 'refunded' then round(br.refund_amount /
        case when br.currency_code = 'USD' then 1 else fx.units_per_usd end, 2)
    end as refund_amount_usd,
    br.load_datetime
from {{ ref('bridge_return_order_product') }}   as br
inner join {{ ref('hub_return_ticket') }}       as hrt
    on br.return_ticket_hk = hrt.return_ticket_hk
left join {{ ref('bv_fx_rate_daily') }}        as fx
    on  fx.rate_date       = (select max(fx2.rate_date) from {{ ref('bv_fx_rate_daily') }} as fx2 where fx2.rate_date <= br.load_datetime::date and fx2.quote_currency = br.currency_code)
    and fx.quote_currency  = br.currency_code

