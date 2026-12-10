{{ automate_dv.pit(
    source_model = 'hub_customer',
    src_pk = 'customer_hk',
    as_of_dates_table = 'as_of_dates',
    satellites = {
        'sat_customer_profile': {'pk': {'PK': 'customer_hk'}, 'ldts': {'LDTS': 'load_datetime'}},
        'sat_customer_email':   {'pk': {'PK': 'customer_hk'}, 'ldts': {'LDTS': 'load_datetime'}},
        'sat_customer_status':  {'pk': {'PK': 'customer_hk'}, 'ldts': {'LDTS': 'load_datetime'}}
    },
    stage_tables_ldts = {
        'stg_crm__customers_hashed': 'load_datetime'
    },
    src_ldts = 'load_datetime'
) }}







