-- Bridge: gộp order line từ shop + reseller thành 1 bảng thống nhất.
-- Downstream chỉ cần SELECT từ đây, không cần biết kênh bán nào.

-- Header đơn web: lấy bản MỚI NHẤT. Không ràng buộc load_datetime của header <= của dòng,
-- vì header thường được nạp SAU dòng (khi đơn đổi status) ⇒ ràng buộc đó làm rơi cả đơn.
with order_shop_latest as (
    select *
    from {{ ref('sat_order_shop') }}
    qualify row_number() over (partition by order_hk order by load_datetime desc) = 1
),

shop_lines as (
    select
        lol.link_order_line_hk,
        lol.order_hk,
        lol.line_no,
        lol.product_hk,
        'web'                                  as channel,
        cast(os.order_ts as date)               as order_date,
        sol.quantity,
        sol.unit_price,
        0                                       as discount_pct,
        os.currency_code,
        sol.load_datetime
    from {{ ref('link_order_line') }}          as lol
    inner join {{ ref('sat_order_line_shop') }} as sol
        on  lol.link_order_line_hk = sol.link_order_line_hk
    inner join order_shop_latest               as os
        on  lol.order_hk = os.order_hk
    where sol.load_datetime = (
        select max(sol2.load_datetime)
        from {{ ref('sat_order_line_shop') }} as sol2
        where sol2.link_order_line_hk = sol.link_order_line_hk
    )
),

reseller_lines as (
    select
        lol.link_order_line_hk,
        lol.order_hk,
        lol.line_no,
        lol.product_hk,
        'reseller'                              as channel,
        sor.order_date,
        sor.quantity,
        sor.unit_price,
        sor.discount_pct,
        sor.currency_code,
        sor.load_datetime
    from {{ ref('link_order_line') }}              as lol
    inner join {{ ref('sat_order_line_reseller') }} as sor
        on  lol.link_order_line_hk = sor.link_order_line_hk
    where sor.load_datetime = (
        select max(sor2.load_datetime)
        from {{ ref('sat_order_line_reseller') }} as sor2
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
    line_no,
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
