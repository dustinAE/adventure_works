-- Soft rule: fill gap ngày nghỉ/cuối tuần trong tỷ giá.
-- Quy tắc: ngày không có rate → lấy rate của ngày làm việc gần nhất trước đó.
--
-- Viết bằng SQL chạy được trên CẢ DuckDB (target dev) lẫn Snowflake:
--   - dãy ngày: dbt_utils.generate_series + dbt.dateadd / dbt.datediff (macro cross-database),
--     thay cho unnest(generate_series(...)) / interval 1 day chỉ DuckDB có.
--     Không dùng CTE đệ quy: Snowflake giới hạn mặc định 100 vòng, dãy ngày ở đây > 900 ngày.
--   - fill gap: mẹo count() over thay cho last_value(... ignore nulls) (cú pháp 2 bên khác nhau).

with bounds as (
    select
        min(rate_date) as start_date,
        max(rate_date) as end_date
    from {{ ref('ref_fx_rates') }}
),

numbers as (
    -- cột generated_number = 1..10000 (~27 năm ngày), lọc bớt ở dưới
    {{ dbt_utils.generate_series(upper_bound=10000) }}
),

date_spine as (
    select
        cast({{ dbt.dateadd('day', 'n.generated_number - 1', 'b.start_date') }} as date) as calendar_date
    from bounds as b
    cross join numbers as n
    where n.generated_number - 1 <= {{ dbt.datediff('b.start_date', 'b.end_date', 'day') }}
),

currency_pairs as (
    select distinct
        base_currency,
        quote_currency
    from {{ ref('ref_fx_rates') }}
),

all_dates_x_pairs as (
    select
        ds.calendar_date,
        cp.base_currency,
        cp.quote_currency
    from date_spine         as ds
    cross join currency_pairs as cp
),

joined as (
    select
        adp.calendar_date   as rate_date,
        adp.base_currency,
        adp.quote_currency,
        fx.units_per_usd
    from all_dates_x_pairs  as adp
    left join {{ ref('ref_fx_rates') }} as fx
        on  adp.calendar_date  = fx.rate_date
        and adp.base_currency  = fx.base_currency
        and adp.quote_currency = fx.quote_currency
),

-- count(cột) bỏ qua NULL → grp chỉ tăng ở ngày CÓ rate. Mỗi nhóm grp = 1 ngày có rate + các ngày trống
-- ngay sau nó, nên max() trong nhóm chính là rate gần nhất trước đó (= last_value ... ignore nulls).
grouped as (
    select
        rate_date,
        base_currency,
        quote_currency,
        units_per_usd,
        count(units_per_usd) over (
            partition by base_currency, quote_currency
            order by rate_date
            rows between unbounded preceding and current row
        ) as grp
    from joined
)

select
    rate_date,
    base_currency,
    quote_currency,
    coalesce(
        units_per_usd,
        max(units_per_usd) over (partition by base_currency, quote_currency, grp)
    ) as units_per_usd
from grouped
