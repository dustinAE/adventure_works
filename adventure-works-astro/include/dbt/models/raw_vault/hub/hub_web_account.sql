{{ automate_dv.hub(
    src_pk = 'web_account_hk',
    src_nk = 'web_account_id',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_shop__accounts_hashed', 'stg_shop__orders_hashed']
) }}
