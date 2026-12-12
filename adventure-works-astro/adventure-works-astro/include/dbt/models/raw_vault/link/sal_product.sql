{{ automate_dv.link(
    src_pk = 'sal_product_hk',
    src_fk = ['product_hk', 'new_product_hk'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_erp__sku_changes_hashed']
) }}
