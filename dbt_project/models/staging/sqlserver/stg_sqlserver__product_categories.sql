with raw_customer_categories as (
    select 
        cast (product_category_key as bigint)  as product_category_key,
        cast (category_name as varchar) as category_name,
        _DLT_LOAD_ID,
        _DLT_ID
    from {{ source('sqlserver', 'PRODUCT_CATEGORIES') }}
)
select 
    product_category_key,
    category_name,
    _DLT_LOAD_ID,
    _DLT_ID
from raw_customer_categories
