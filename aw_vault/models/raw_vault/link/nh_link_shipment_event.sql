-- Sự kiện kho không bao giờ đổi sau khi phát sinh → non-historized link:
-- payload nằm luôn trong link, không cần satellite.
{{ automate_dv.nh_link(
    src_pk = 'link_shipment_event_hk',
    src_fk = ['order_hk'],
    src_payload = ['event_id', 'event_type', 'event_ts', 'warehouse_code', 'carrier'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_wms__shipment_events_hashed'
) }}
