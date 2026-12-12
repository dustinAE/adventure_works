-- Dimension: territory.
-- Nguồn: hub_territory + latest sat_territory_erp.

select
    ht.territory_hk,
    ht.territory_code,
    st.sales_territory_key,
    st.region,
    st.country,
    st.continent,
    st.currency_code
from "lab"."dev_raw_vault"."hub_territory"      as ht
inner join "lab"."dev_raw_vault"."sat_territory_erp" as st
    on ht.territory_hk = st.territory_hk
where st.load_datetime = (
    select max(s2.load_datetime)
    from "lab"."dev_raw_vault"."sat_territory_erp" as s2
    where s2.territory_hk = st.territory_hk
)