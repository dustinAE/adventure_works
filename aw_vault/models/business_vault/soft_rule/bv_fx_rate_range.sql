-- Soft rule: tỷ giá dạng khoảng [valid_from, valid_to).
-- Đơn đặt ngày không có tỷ giá (cuối tuần, ngày 4–5) lấy tỷ giá của ngày gần nhất trước đó;
-- khoảng cuối mở tới 9999-12-31 nên đơn sau ngày tỷ giá cuối vẫn có tỷ giá.
with rates as (
    select quote_currency as currency_code, rate_date, units_per_usd
    from {{ ref('ref_fx_rates') }}
    qualify row_number() over (partition by quote_currency, rate_date order by load_datetime desc) = 1
)

select
    currency_code,
    rate_date as valid_from,
    coalesce(lead(rate_date) over (partition by currency_code order by rate_date),
             date '9999-12-31') as valid_to,
    units_per_usd
from rates

union all

select 'USD', date '1900-01-01', date '9999-12-31', 1
