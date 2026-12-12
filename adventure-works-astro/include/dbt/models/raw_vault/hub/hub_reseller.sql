{{ automate_dv.hub(
    src_pk = 'reseller_hk',
    src_nk = 'reseller_code',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_reseller__resellers_hashed', 'stg_reseller__order_lines_hashed']
) }}
