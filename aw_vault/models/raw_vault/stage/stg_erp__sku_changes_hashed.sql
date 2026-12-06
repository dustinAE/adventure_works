{%- set yaml_metadata -%}
source_model: stg_erp__sku_changes
derived_columns:
  record_source: "!ERP.SKU_CHANGES"
  load_datetime: _loaded_at
  effective_from: "CAST(effective_date AS TIMESTAMP)"
hashed_columns:
  product_hk: old_sku                   # SKU cũ
  new_product_hk: new_sku               # SKU mới (cùng sản phẩm)
  sal_product_hk: [old_sku, new_sku]
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}
