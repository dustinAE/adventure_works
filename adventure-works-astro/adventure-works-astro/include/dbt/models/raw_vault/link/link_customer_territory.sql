{{ automate_dv.link(
    src_pk = 'link_customer_territory_hk',
    src_fk = ['customer_hk', 'territory_hk'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_crm__customers_hashed']
) }}
