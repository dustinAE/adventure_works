{%- set yaml_metadata -%}
source_model: stg_ref__fx_rates
derived_columns:
  record_source: "!REF.FX_RATES"
  load_datetime: _loaded_at
  # ref_table cần MỘT cột khoá; khoá tự nhiên của tỷ giá là (rate_date, quote_currency)
  fx_rate_key: "CONCAT(quote_currency, '|', CAST(rate_date AS VARCHAR))"
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=none,
                     ranked_columns=none) }}
