-- Dimension: reseller + current territory.
-- Nguồn: hub_reseller + latest sat_reseller + eff_sat_reseller_territory (open).

with latest_reseller as (
    select
        sr.reseller_hk,
        sr.reseller_name,
        sr.business_type,
        sr.joined_date
    from "lab"."dev_raw_vault"."sat_reseller" as sr
    where sr.load_datetime = (
        select max(s2.load_datetime)
        from "lab"."dev_raw_vault"."sat_reseller" as s2
        where s2.reseller_hk = sr.reseller_hk
    )
),

current_territory as (
    select
        eff.reseller_hk,
        eff.territory_hk,
        eff.start_date as territory_start_date
    from "lab"."dev_raw_vault"."eff_sat_reseller_territory" as eff
    inner join "lab"."dev_raw_vault"."link_reseller_territory" as lrt
        on eff.link_reseller_territory_hk = lrt.link_reseller_territory_hk
    where eff.end_date = cast('9999-12-31 23:59:59.999999' as timestamp)
)

select
    hr.reseller_hk,
    hr.reseller_code,
    lr.reseller_name,
    lr.business_type,
    lr.joined_date,
    ct.territory_hk,
    dt.territory_code,
    dt.region,
    dt.country,
    dt.continent
from "lab"."dev_raw_vault"."hub_reseller"          as hr
inner join latest_reseller              as lr  on hr.reseller_hk = lr.reseller_hk
left join current_territory             as ct  on hr.reseller_hk = ct.reseller_hk
left join "lab"."dev_information_marts"."dim_territory"    as dt  on ct.territory_hk = dt.territory_hk