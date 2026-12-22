-- Business satellite: resolve product identity (SAL) + flatten category hierarchy.
-- Nếu product đổi SKU (sal_product), dùng product_hk mới làm master.
-- Enrich thêm subcategory_name, category_name từ ERP dimension.
 
with latest_product as (
    select
        sat.product_hk,
        sat.product_key,
        sat.product_name,
        sat.model_name,
        sat.product_description,
        sat.product_color,
        sat.product_size,
        sat.product_style,
        sat.product_subcategory_key,
        sat.standard_cost,
        sat.list_price,
        sat.load_datetime
    from {{ ref('sat_product_erp') }} as sat
    where sat.load_datetime = (
        select max(s2.load_datetime)
        from {{ ref('sat_product_erp') }} as s2
        where s2.product_hk = sat.product_hk
    )
),

-- resolve same-as link: old product_hk → master (new) product_hk
{# resolved as (
    select
        lp.product_hk                                       as original_product_hk,
        coalesce(sal.new_product_hk, lp.product_hk)         as product_hk,
        lp.product_key,
        lp.product_name,
        lp.model_name,
        lp.product_description,
        lp.product_color,
        lp.product_size,
        lp.product_style,
        lp.product_subcategory_key,
        lp.standard_cost,
        lp.list_price,
        lp.load_datetime
    from latest_product as lp
    left join {{ ref('sal_product') }} as sal
        on lp.product_hk = sal.product_hk
) #}
resolved as (
    select lp.*, map.original_product_hk
    from latest_product as lp
    left join {{ ref('bv_product_same_as') }} map
        on lp.product_hk = map.original_product_hk
    where map.original_product_hk = map.product_hk      --- gain hiện tại mỗi sản phẩm Sản phẩm | chỉ có 1 mã ra 1 dòng, hai cột bằng nhau.
--- Sản phẩm có 2 mã ra 2 dòng:
--- dòng mã cũ: hai cột lệch nhau (A → B)
--- dòng mã mới: hai cột bằng nhau (B → B) 
),


-- flatten category hierarchy
enriched as (
    select
        r.original_product_hk,
        r.product_hk,
        r.product_key,
        r.product_name,
        r.model_name,
        r.product_description,
        r.product_color,
        r.product_size,
        r.product_style,
        sc.subcategory_name,
        cat.category_name,
        r.standard_cost,
        r.list_price,
        r.load_datetime
    from resolved  as r
    left join {{ ref('stg_erp__product_subcategories') }} as sc
        on r.product_subcategory_key = sc.product_subcategory_key
    left join {{ ref('stg_erp__product_categories') }} as cat
        on sc.product_category_key = cat.product_category_key
)

select * from enriched
