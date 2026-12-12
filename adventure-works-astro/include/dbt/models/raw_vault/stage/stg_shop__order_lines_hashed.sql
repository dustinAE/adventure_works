{%- set yaml_metadata -%}
source_model: stg_shop__order_lines
derived_columns:
  record_source: "!SHOP.ORDER_LINES"
  load_datetime: _loaded_at
hashed_columns:
  order_hk: order_number
  product_hk: product_sku
  link_order_line_hk: [order_number, product_sku, line_no]
  order_line_shop_hashdiff:
    is_hashdiff: true
    columns: [quantity, unit_price]
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                        ranked_columns=none) }}