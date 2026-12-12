with bounds as (
    select min(load_datetime) as start_ts, max(load_datetime) as end_ts
    from (
        select load_datetime from "lab"."dev_raw_vault"."hub_customer"
        union all select load_datetime from "lab"."dev_raw_vault"."hub_order"
        union all select load_datetime from "lab"."dev_raw_vault"."hub_product"
        union all select load_datetime from "lab"."dev_raw_vault"."hub_reseller"
    ) t
)
select unnest(generate_series(start_ts, end_ts, interval 1 day)) as as_of_date
from bounds