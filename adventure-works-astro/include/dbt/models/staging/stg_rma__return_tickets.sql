WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'rma',
            'return_tickets'
        ) }}
)
SELECT
    TRIM(ticket_id) AS ticket_id,
    TRIM(order_number) AS order_number,
    TRIM(sku) AS product_sku,
    quantity,
    TRIM(reason) AS reason,
    TRIM(status) AS status,
    refund_amount,
    COALESCE(UPPER(TRIM(currency_code)),'N/A') AS currency_code,
    created_at,
    updated_at,
    _loaded_at
FROM
    source
