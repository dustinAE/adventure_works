{%- set yaml_metadata -%}
source_model: stg_shop__accounts
derived_columns:
  record_source: "!SHOP.ACCOUNTS"
  load_datetime: _loaded_at
  customer_code: crm_customer_code      # alias về cùng tên cột để hub_customer nhận
hashed_columns:
  web_account_hk: web_account_id
  customer_hk: crm_customer_code        # NULL khi CRM chưa đồng bộ → hub tự bỏ qua
  link_account_customer_hk: [web_account_id, crm_customer_code]
  master_web_account_hk: merged_into_account_id
  sal_web_account_hk: [web_account_id, merged_into_account_id]
  web_account_hashdiff:
    is_hashdiff: true
    columns: [email, display_name, crm_customer_code, account_status]
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                        ranked_columns=none) }}