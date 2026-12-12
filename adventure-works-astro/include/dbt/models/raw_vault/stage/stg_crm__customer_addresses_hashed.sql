{%- set yaml_metadata -%}
source_model: stg_crm__customer_addresses
derived_columns:
  record_source: "!CRM.CUSTOMER_ADDRESSES"
  load_datetime: _loaded_at
  effective_from: "CAST(_extract_date AS TIMESTAMP)"
hashed_columns:
  customer_hk: customer_code
  customer_address_hashdiff:
    is_hashdiff: true
    columns: [address_type, address_line1, city, state_province, postal_code, country_code]
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}
