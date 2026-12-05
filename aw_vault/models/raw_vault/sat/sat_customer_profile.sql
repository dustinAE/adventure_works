{{
    automate_dv.sat(src_pk='customer_hk',
                    src_hashdiff='customer_profile_hashdiff',
                    src_payload=['title', 'first_name', 'last_name', 'birth_date', 'gender'],
                    src_eff='effective_from',
                    src_ldts='load_datetime',
                    src_source='record_source',
                    source_model='stg_crm__customers_hashed')
}}