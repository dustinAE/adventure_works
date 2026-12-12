WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'shop',
            'orders'
        ) }}
)
SELECT
    TRIM(order_number) AS order_number,
    TRIM(web_account_id) AS web_account_id,
    sales_territory_key,
    UPPER(TRIM(currency_code)) AS currency_code,
    order_ts,
    TRIM(payment_method) AS payment_method,
    TRIM(status) AS status,
    updated_at,
    _loaded_at
FROM
    source
