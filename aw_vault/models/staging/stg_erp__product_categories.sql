WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'erp',
            'product_categories'
        ) }}
)
SELECT
    product_category_key,
    TRIM(category_name) AS category_name,
    _loaded_at
FROM
    source
