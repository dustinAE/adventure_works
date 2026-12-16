WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'shop',
            'order_lines'
        ) }}
)
-- P1 (ngày 7): connector có thể ghi cùng một batch 2 lần → dòng trùng tuyệt đối (mọi cột, kể cả _loaded_at).
-- DISTINCT chỉ gộp bản sao y hệt; restate thật (cùng order_number + line_no, _loaded_at mới) vẫn giữ nguyên.
SELECT DISTINCT
    TRIM(order_number) AS order_number,
    line_no,
    TRIM(sku) AS product_sku,
    quantity,
    unit_price,
    _loaded_at
FROM
    source
