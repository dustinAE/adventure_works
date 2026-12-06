{{ automate_dv.hub(
    src_pk = 'customer_hk',
    src_nk = 'customer_code',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_crm__customers_hashed', 'stg_shop__accounts_hashed']
) }}
