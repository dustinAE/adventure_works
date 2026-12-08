{%- set yaml_metadata -%}
source_model: stg_crm__customers              # tên model lớp 1 (chuỗi → automate_dv tự gọi ref())
derived_columns:
  record_source: "!CRM.CUSTOMERS"            # hằng số: bắt đầu bằng "!"
  load_datetime: _loaded_at          # lấy từ cột nào của lớp 1?
  effective_from: "CAST(_extract_date AS TIMESTAMP)"
  # cho eff_sat_customer_territory: quan hệ mở từ ngày thấy trong extract, chưa đóng
  start_date: "CAST(_extract_date AS TIMESTAMP)"
  end_date: "CAST('9999-12-31 23:59:59.999999' AS TIMESTAMP)"
hashed_columns:
  customer_hk: customer_code             # hash của business key nào?
  territory_hk: territory_code
  link_customer_territory_hk: [customer_code, territory_code]
  customer_profile_hashdiff: 
    is_hashdiff: true
    columns: [title, first_name, last_name, birth_date, gender]
  customer_status_hashdiff:
    is_hashdiff: true
    columns: [marital_status, annual_income, total_children, education_level, occupation, home_owner]
  customer_email_hashdiff:
    is_hashdiff: true
    columns: [email]



{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}