{{ automate_dv.sat(
    src_pk = 'customer_hk',
    src_hashdiff = 'customer_territory_hashdiff',
    src_payload = ['territory_code'],
    src_eff = 'effective_from',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_crm__customers_hashed'
) }}
