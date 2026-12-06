WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'shop',
            'order_lines'
        ) }}
)
SELECT
    TRIM(order_number) AS order_number,
    line_no,
    TRIM(sku) AS product_sku,
    quantity,
    unit_price,
    _loaded_at
FROM
    source
