{{ automate_dv.link(
    src_pk = 'sal_web_account_hk',
    src_fk = ['web_account_hk', 'master_web_account_hk'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_shop__accounts_hashed'
) }}