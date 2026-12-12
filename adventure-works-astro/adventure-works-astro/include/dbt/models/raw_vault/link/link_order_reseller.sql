{{ automate_dv.link(
    src_pk = 'link_order_reseller_hk',
    src_fk = ['order_hk', 'reseller_hk'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_reseller__order_lines_hashed']
) }}
