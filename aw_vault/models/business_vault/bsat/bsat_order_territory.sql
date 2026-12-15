with order_shop_latest as (
    select order_hk, sales_territory_key
    from {{ ref('sat_order_shop') }}
    qualify row_number() over (partition by order_hk 
    order by load_datetime desc) = 1
),
territory_map as (
    select s.sales_territory_key, h.territory_code
    from {{ ref('sat_territory_erp') }} as s
    inner join {{ ref('hub_territory') }} as h on s.territory_hk = h.territory_hk
    qualify row_number() over (partition by s.territory_hk order by s.load_datetime desc) = 1
),
shop_territory as (
    select os.order_hk, 'web' as channel, tm.territory_code
    from order_shop_latest as os
    left join territory_map as tm on os.sales_territory_key = tm.sales_territory_key
)
,reseller_orders as (
    select distinct lol.order_hk, lor.reseller_hk, sor.order_date
    from {{ ref('link_order_line') }}              as lol
    inner join {{ ref('sat_order_line_reseller') }} as sor
        on lol.link_order_line_hk = sor.link_order_line_hk
    inner join {{ ref('link_order_reseller') }}     as lor
        on lol.order_hk = lor.order_hk
),
reseller_territory as (
    select e.reseller_hk, h.territory_code,
           cast(e.start_date as date) as start_date,
           cast(e.end_date   as date) as end_date
    from {{ ref('eff_sat_reseller_territory') }} as e
    inner join {{ ref('hub_territory') }} as h on e.territory_hk = h.territory_hk
    qualify row_number() over (partition by e.link_reseller_territory_hk order by e.load_datetime desc) = 1
),
reseller_territory_range as (
    select reseller_hk, territory_code,
           case when row_number() over (partition by reseller_hk order by start_date) = 1
                then date '1900-01-01' else start_date end as valid_from,
           end_date as valid_to
    from reseller_territory
),
reseller_order_territory as (
    select ro.order_hk, 'reseller' as channel, rt.territory_code
    from reseller_orders as ro
    left join reseller_territory_range as rt
        on  ro.reseller_hk = rt.reseller_hk
        and ro.order_date >= rt.valid_from
        and ro.order_date <  rt.valid_to
)
select * from shop_territory
union all
select * from reseller_order_territory