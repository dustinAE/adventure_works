-- Net amount âm = dữ liệu bất thường (không phải return — return nằm ở fct_returns).
select
    link_order_line_hk,
    order_number,
    net_amount,
    net_amount_usd
from "lab"."dev_information_marts"."fct_sales"
where net_amount < 0
   or net_amount_usd < 0