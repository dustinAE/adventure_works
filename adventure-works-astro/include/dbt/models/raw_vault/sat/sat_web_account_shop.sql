{{ automate_dv.sat(
    src_pk = 'web_account_hk',
    src_hashdiff = 'web_account_hashdiff',
    src_payload = ['email', 'display_name', 'crm_customer_code', 'account_status'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_shop__accounts_hashed'
) }}
