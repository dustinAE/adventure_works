WITH source AS (
    SELECT
        *
    FROM
        {{ source(
            'wms',
            'shipment_events'
        ) }}
)
SELECT
    TRIM(event_id) AS event_id,
    TRIM(order_ref) AS order_ref,
    TRIM(event_type) AS event_type,
    event_ts,
    TRIM(warehouse_code) AS warehouse_code,
    TRIM(carrier) AS carrier,
    _loaded_at
FROM
    source
