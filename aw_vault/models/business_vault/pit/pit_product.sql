/*
  PIT cho hub_product, viết bằng SQL thuần (không dùng automate_dv.pit vì macro đã deprecated).

  Mỗi dòng = 1 product tại 1 as_of_date, trỏ tới phiên bản sat_product_erp đang có hiệu lực
  (load_datetime mới nhất <= as_of_date). Chưa có phiên bản nào → ghost record (hash toàn '0', 1900-01-01).

  Khác macro: chỉ ghép product với các ngày TỪ KHI product xuất hiện trong hub
  (hub.load_datetime <= as_of_date) thay vì ON (1=1) → không sinh dòng ghost vô nghĩa trước ngày tồn tại.
*/

with as_of_dates as (
    select as_of_date from {{ ref('as_of_dates') }}
),

hub as (
    select product_hk, load_datetime from {{ ref('hub_product') }}
),

-- khung: mỗi product × mỗi ngày kể từ khi product có trong hub
spine as (
    select h.product_hk, d.as_of_date
    from hub h
    inner join as_of_dates d
        on h.load_datetime <= d.as_of_date
),

-- phiên bản sat_product_erp mới nhất tính đến as_of_date
erp as (
    select s.product_hk, s.as_of_date, max(sat.load_datetime) as erp_ldts
    from spine s
    left join {{ ref('sat_product_erp') }} sat
        on  sat.product_hk = s.product_hk
        and sat.load_datetime <= s.as_of_date
    group by s.product_hk, s.as_of_date
)

select
    product_hk,
    as_of_date,
    -- ghost key phải CÙNG KIỂU với hash key: DuckDB (shim) hash ra VARCHAR, Snowflake (automate_dv) ra BINARY(16)
    case when erp_ldts is null
         then {% if target.type == 'duckdb' %}repeat('0', 32){% else %}to_binary(repeat('0', 32), 'HEX'){% endif %}
         else product_hk
    end                                                                  as sat_product_erp_pk,
    coalesce(erp_ldts, cast('1900-01-01 00:00:00' as timestamp))         as sat_product_erp_ldts
from erp
