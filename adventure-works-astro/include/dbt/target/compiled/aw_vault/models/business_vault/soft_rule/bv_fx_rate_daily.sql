-- Soft rule: fill gap ngày nghỉ/cuối tuần trong tỷ giá.
-- Quy tắc: ngày không có rate → lấy rate của ngày làm việc gần nhất trước đó.

with date_spine as (
    select unnest(generate_series(
        (select min(rate_date) from "lab"."dev_raw_vault"."ref_fx_rates"),
        (select max(rate_date) from "lab"."dev_raw_vault"."ref_fx_rates"),
        interval 1 day
    ))::date as calendar_date
),

currency_pairs as (
    select distinct
        base_currency,
        quote_currency
    from "lab"."dev_raw_vault"."ref_fx_rates"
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
    left join "lab"."dev_raw_vault"."ref_fx_rates" as fx
        on  adp.calendar_date  = fx.rate_date
        and adp.base_currency  = fx.base_currency
        and adp.quote_currency = fx.quote_currency
)

select
    rate_date,
    base_currency,
    quote_currency,
    coalesce(
        units_per_usd,
        last_value(units_per_usd ignore nulls) over (
            partition by base_currency, quote_currency
            order by rate_date
            rows between unbounded preceding and current row
        )
    ) as units_per_usd
from joined