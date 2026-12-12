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
    fx.units_per_usd,
    br.refund_amount / fx.units_per_usd    as refund_amount_usd,
    br.load_datetime
from "lab"."dev_business_vault"."bridge_return_order_product"   as br
inner join "lab"."dev_raw_vault"."hub_return_ticket"       as hrt
    on br.return_ticket_hk = hrt.return_ticket_hk
left join "lab"."dev_business_vault"."bv_fx_rate_daily"        as fx
    on  fx.rate_date       = (select max(fx2.rate_date) from "lab"."dev_business_vault"."bv_fx_rate_daily" as fx2 where fx2.rate_date <= hrt.load_datetime::date and fx2.quote_currency = br.currency_code)
    and fx.quote_currency  = br.currency_code