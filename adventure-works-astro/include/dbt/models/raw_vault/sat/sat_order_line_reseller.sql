{{ automate_dv.sat(
    src_pk = 'link_order_line_hk',
    src_hashdiff = 'order_line_reseller_hashdiff',
    src_payload = ['order_date', 'quantity', 'unit_price', 'discount_pct', 'currency_code'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_reseller__order_lines_hashed'
) }}
