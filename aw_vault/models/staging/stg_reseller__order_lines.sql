WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'reseller',
            'order_lines'
        ) }}
)
SELECT
    TRIM(order_ref) AS order_ref,
    line_no,
    TRIM(reseller_code) AS reseller_code,
    order_date,
    TRIM(sku) AS product_sku,
    quantity,
    unit_price,
    discount_pct,
    UPPER(TRIM(currency_code)) AS currency_code,
    _file_name,
    _loaded_at
FROM
    source
