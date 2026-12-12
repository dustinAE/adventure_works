{{ automate_dv.sat(
    src_pk = 'link_order_line_hk',
    src_hashdiff = 'order_line_shop_hashdiff',
    src_payload = ['quantity', 'unit_price'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_shop__order_lines_hashed'
) }}
