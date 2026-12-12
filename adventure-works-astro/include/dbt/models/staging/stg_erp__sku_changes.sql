WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'erp',
            'sku_changes'
        ) }}
)
SELECT
    TRIM(old_sku) AS old_sku,
    TRIM(new_sku) AS new_sku,
    product_key,
    effective_date,
    _loaded_at
FROM
    source
