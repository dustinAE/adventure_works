{{ automate_dv.sat(
    src_pk = 'order_hk',
    src_hashdiff = 'order_shop_hashdiff',
    src_payload = ['sales_territory_key', 'currency_code', 'order_ts', 'payment_method', 'status'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_shop__orders_hashed'
) }}
