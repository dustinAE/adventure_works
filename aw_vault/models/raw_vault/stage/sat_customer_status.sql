{{
    automate_dv.sat(src_pk='customer_hk',
                    src_hashdiff='customer_status_hashdiff',
                    src_payload=['marital_status', 'annual_income', 'total_children',
                                 'education_level', 'occupation', 'home_owner'],
                    src_eff='effective_from',
                    src_ldts='load_datetime',
                    src_source='record_source',
                    source_model='stg_crm__customers_hashed')
}}