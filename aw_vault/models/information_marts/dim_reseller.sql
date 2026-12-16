-- Dimension: reseller + current territory.
-- Nguồn: hub_reseller + latest sat_reseller + eff_sat_reseller_territory (open).

with latest_reseller as (
    select
        sr.reseller_hk,
        sr.reseller_name,
        sr.business_type,
        sr.joined_date
    from {{ ref('sat_reseller') }} as sr
    where sr.load_datetime = (
        select max(s2.load_datetime)
        from {{ ref('sat_reseller') }} as s2
        where s2.reseller_hk = sr.reseller_hk
    )
),
eff_sat_reseller_territory_info as (
    select 
    eff.reseller_hk,
        eff.territory_hk,
        eff.start_date as territory_start_date,
        link_reseller_territory_hk, end_date
    from {{ ref('eff_sat_reseller_territory') }} as eff
qualify row_number() over(partition by link_reseller_territory_hk, start_date order by load_datetime desc) =1
),

current_territory as (
    select
        eff.reseller_hk,
        eff.territory_hk,
        eff.territory_start_date
    from eff_sat_reseller_territory_info as eff
    inner join {{ ref('link_reseller_territory') }} as lrt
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
from {{ ref('hub_reseller') }}          as hr
inner join latest_reseller              as lr  on hr.reseller_hk = lr.reseller_hk
left join current_territory             as ct  on hr.reseller_hk = ct.reseller_hk
left join {{ ref('dim_territory') }}    as dt  on ct.territory_hk = dt.territory_hk
