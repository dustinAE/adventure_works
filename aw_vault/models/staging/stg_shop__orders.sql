WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'shop',
            'orders'
        ) }}
)
-- P1 (ngày 7): connector có thể ghi cùng một batch 2 lần → dòng trùng tuyệt đối (mọi cột, kể cả _loaded_at).
-- DISTINCT chỉ gộp bản sao y hệt; 2 dòng cùng order_number mà khác nội dung vẫn bị test unique bắt.
SELECT DISTINCT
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
