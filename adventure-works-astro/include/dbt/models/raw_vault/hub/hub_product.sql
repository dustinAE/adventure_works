{{ automate_dv.hub(
    src_pk = 'product_hk',
    src_nk = 'product_sku',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_erp__products_hashed', 'stg_shop__order_lines_hashed', 'stg_reseller__order_lines_hashed', 'stg_rma__return_tickets_hashed']
) }}
