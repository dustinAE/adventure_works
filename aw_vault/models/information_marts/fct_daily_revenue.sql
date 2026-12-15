


-- F2: ngày × kênh × territory, bỏ đơn hủy. Cộng gộp từ F1 để hai bảng luôn khớp nhau.
select
    order_date,
    channel,
    territory_code,
    count(distinct order_number)   as order_count,
    sum(quantity)                  as quantity,
    round(sum(amount_usd), 2)      as revenue_usd
from {{ ref('fct_order_lines') }}
where not is_cancelled
group by order_date, channel, territory_code
























