WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'erp',
            'product_subcategories'
        ) }}
)
SELECT
    product_subcategory_key,
    TRIM(subcategory_name) AS subcategory_name,
    product_category_key,
    _loaded_at
FROM
    source
