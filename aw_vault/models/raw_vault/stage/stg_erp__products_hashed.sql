

{%- set yaml_metadata -%}
source_model: stg_erp__products
derived_columns:
  record_source: "!ERP.PRODUCTS"
  load_datetime: _loaded_at
hashed_columns:
  product_hk: product_sku
  product_erp_hashdiff:
    is_hashdiff: true
    columns: [product_key, product_name, model_name, product_description, product_color,
              product_size, product_style, product_subcategory_key, standard_cost, list_price]

{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}    