WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'erp',
            'products'
        ) }}
)
SELECT
    product_key,
    TRIM(product_sku) AS product_sku,
    TRIM(product_name) AS product_name,
    TRIM(model_name) AS model_name,
    TRIM(product_description) AS product_description,
    TRIM(product_color) AS product_color,
    TRIM(product_size) AS product_size,
    TRIM(product_style) AS product_style,
    product_subcategory_key,
    standard_cost,
    list_price,
    updated_at,
    _loaded_at
FROM
    source
