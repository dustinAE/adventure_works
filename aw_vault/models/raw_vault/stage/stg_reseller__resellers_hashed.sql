{%- set yaml_metadata -%}
source_model: stg_reseller__resellers
derived_columns:
  record_source: "!RESELLER.RESELLERS"
  load_datetime: _loaded_at
  effective_from: "CAST(territory_effective_from AS TIMESTAMP)"
  # cho eff_sat_reseller_territory: hiệu lực từ ngày nguồn khai báo (có thể lùi về quá khứ)
  start_date: "CAST(territory_effective_from AS TIMESTAMP)"
  end_date: "CAST('9999-12-31 23:59:59.999999' AS TIMESTAMP)"
hashed_columns:
  reseller_hk: reseller_code
  territory_hk: territory_code
  link_reseller_territory_hk: [reseller_code, territory_code]
  reseller_hashdiff:
    is_hashdiff: true
    columns: [reseller_name, business_type, joined_date]
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}
