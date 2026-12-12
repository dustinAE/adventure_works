-- Dimension: product resolved + enriched with category hierarchy.
-- Nguồn: bv_sat_product_resolved (đã resolve SAL + flatten subcategory/category).

select
    hp.product_hk,
    hp.product_sku,
    pr.product_key,
    pr.product_name,
    pr.model_name,
    pr.product_description,
    pr.product_color,
    pr.product_size,
    pr.product_style,
    pr.subcategory_name,
    pr.category_name,
    pr.standard_cost,
    pr.list_price
from "lab"."dev_raw_vault"."hub_product"              as hp
inner join "lab"."dev_business_vault"."bv_sat_product_resolved" as pr
    on hp.product_hk = pr.product_hk