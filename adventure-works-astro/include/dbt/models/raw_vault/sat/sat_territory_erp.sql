{{ automate_dv.sat(
    src_pk = 'territory_hk',
    src_hashdiff = 'territory_hashdiff',
    src_payload = ['sales_territory_key', 'region', 'country', 'continent', 'currency_code'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_erp__territories_hashed'
) }}
