{{ automate_dv.pit(
    source_model = 'hub_reseller',
    src_pk = 'reseller_hk',
    as_of_dates_table = 'as_of_dates',
    satellites = {
       'sat_reseller':  {'pk': {'PK': 'reseller_hk'}, 'ldts': {'LDTS': 'load_datetime'}}
    },
    stage_tables_ldts = {
        'stg_reseller__resellers_hashed': 'load_datetime'
    },
    src_ldts = 'load_datetime'
) }}



