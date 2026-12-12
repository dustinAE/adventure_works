-- Một order line không thể xuất hiện ở cả 2 kênh shop và reseller.
-- Nếu có → logic dedup/union trong bridge_order_line bị sai.
select
    link_order_line_hk,
    count(distinct channel) as channel_count
from "lab"."dev_business_vault"."bridge_order_line"
group by link_order_line_hk
having count(distinct channel) > 1