{{ automate_dv.pit(
    source_model = 'hub_order',
    src_pk = 'order_hk',
    as_of_dates_table = 'as_of_dates',
    satellites = {
        'sat_order_line_shop': {'pk': {'PK': 'link_order_line_hk'}, 'ldts': {'LDTS': 'load_datetime'}},
        'sat_product_erp':  {'pk': {'PK': 'order_hk'}, 'ldts': {'LDTS': 'load_datetime'}},
        'sat_order_shop':  {'pk': {'PK': 'customer_hk'}, 'ldts': {'LDTS': 'load_datetime'}}
    },
    stage_tables_ldts = {
        'stg_shop__orders_hashed': 'load_datetime'
    },
    src_ldts = 'load_datetime'
) }}



