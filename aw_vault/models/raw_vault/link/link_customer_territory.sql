{{ automate_dv.link(
    src_pk = 'link_customer_territory_hk',
    src_fk = ['customer_hk', 'territory_hk'],
    src_ldts = '_loaded_at',
    src_source = 'record_source',
    source_model = ['stg_crm__customers_hashed']
) }}
