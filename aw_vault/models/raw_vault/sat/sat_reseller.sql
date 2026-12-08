{{ automate_dv.sat(
    src_pk = 'reseller_hk',
    src_hashdiff = 'reseller_hashdiff',
    src_payload = ['reseller_name', 'business_type', 'joined_date'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_reseller__resellers_hashed'
) }}
