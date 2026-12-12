{{ automate_dv.link(
    src_pk = 'link_order_account_hk',
    src_fk = ['order_hk', 'web_account_hk'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_shop__orders_hashed']
) }}
