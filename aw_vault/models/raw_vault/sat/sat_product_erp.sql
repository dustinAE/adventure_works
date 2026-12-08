{{ automate_dv.sat(
    src_pk = 'product_hk',
    src_hashdiff = 'product_erp_hashdiff',
    src_payload = ['product_key', 'product_name', 'model_name', 'product_description', 'product_color',
                   'product_size', 'product_style', 'product_subcategory_key', 'standard_cost', 'list_price'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_erp__products_hashed'
) }}
