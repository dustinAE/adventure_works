{{ automate_dv.hub(
    src_pk = 'order_hk',
    src_nk = 'order_number',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_shop__orders_hashed', 'stg_shop__order_lines_hashed', 'stg_reseller__order_lines_hashed', 'stg_wms__shipment_events_hashed', 'stg_rma__return_tickets_hashed']
) }}
