
{# with bounds as (
    select min(load_datetime) as start_ts, max(load_datetime) as end_ts
    from (
        select load_datetime from {{ ref('hub_customer') }}
        union all select load_datetime from {{ ref('hub_order') }}
        union all select load_datetime from {{ ref('hub_product') }}
        union all select load_datetime from {{ ref('hub_reseller') }}
    ) t
)
select unnest(generate_series(start_ts, end_ts, interval 1 day)) as as_of_date
from bounds #}


{%- set all_loads -%}
    (
        select load_datetime from {{ ref('hub_customer') }}
        union all select load_datetime from {{ ref('hub_order') }}
        union all select load_datetime from {{ ref('hub_product') }}
        union all select load_datetime from {{ ref('hub_reseller') }}
    )
{%- endset -%}

{%- set start_date = "(select min(load_datetime)::date from " ~ all_loads ~ " t)" -%}
{%- set end_date   = "(select dateadd(day, 1, max(load_datetime)::date) from " ~ all_loads ~ " t)" -%}

with spine as (
    {{ dbt_utils.date_spine(datepart="day", start_date=start_date, end_date=end_date) }}
)
select date_day as as_of_date
from spine