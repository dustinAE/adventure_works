{{ automate_dv.hub(
    src_pk = 'territory_hk',
    src_nk = 'territory_code',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_erp__territories_hashed', 'stg_crm__customers_hashed', 'stg_reseller__resellers_hashed']
) }}
