{{ automate_dv.link(
    src_pk = 'link_reseller_territory_hk',
    src_fk = ['reseller_hk', 'territory_hk'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_reseller__resellers_hashed']
) }}
