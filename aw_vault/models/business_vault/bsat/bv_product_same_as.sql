-- Ánh xạ mọi product_hk về product_hk master (SKU mới nhất).
-- Grain: 1 dòng / product_hk trong hub.

with hub_product as (
    select product_hk
    from {{ ref('hub_product') }}
),sal_product as (
    select new_product_hk, product_hk
    from {{ ref('sal_product') }}
)

select 
    hp.product_hk as original_product_hk,
    coalesce(sal.new_product_hk, hp.product_hk) as product_hk
from hub_product as hp
left join  sal_product as sal
    on hp.product_hk = sal.product_hk


