-- Business satellite: territory hiện tại (đang mở) của mỗi customer.
-- Dùng eff_sat_customer_territory: quan hệ mở có end_date = 9999-12-31.

with current_link as (
    select
        eff.customer_hk,
        eff.territory_hk,
        eff.start_date      as territory_start_date,
        eff.load_datetime
    from {{ ref('eff_sat_customer_territory') }} as eff
    inner join {{ ref('link_customer_territory') }} as lct
        on eff.link_customer_territory_hk = lct.link_customer_territory_hk
    qualify row_number() over(partition by eff.link_customer_territory_hk order by eff.load_datetime desc) = 1
    and eff.end_date = cast('9999-12-31 23:59:59.999999' as timestamp)
),

territory_detail as (
    select
        st.territory_hk,
        ht.territory_code,
        st.sales_territory_key,
        st.region,
        st.country,
        st.continent,
        st.currency_code
    from {{ ref('sat_territory_erp') }} as st
    inner join {{ ref('hub_territory') }} as ht
        on st.territory_hk = ht.territory_hk
    where st.load_datetime = (
        select max(s2.load_datetime)
        from {{ ref('sat_territory_erp') }} as s2
        where s2.territory_hk = st.territory_hk
    )
)

select
    cl.customer_hk,
    cl.territory_hk,
    td.territory_code,
    td.sales_territory_key,
    td.region,
    td.country,
    td.continent,
    td.currency_code,
    cl.territory_start_date,
    cl.load_datetime
from current_link as cl
inner join territory_detail as td
    on cl.territory_hk = td.territory_hk
