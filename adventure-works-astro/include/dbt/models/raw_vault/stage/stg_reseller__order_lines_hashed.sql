{%- set yaml_metadata -%}
source_model: stg_reseller__order_lines
derived_columns:
  record_source: "!RESELLER.ORDER_LINES"
  load_datetime: _loaded_at
  order_number: order_ref               # alias để hub_order nhận chung với shop
hashed_columns:
  order_hk: order_ref
  reseller_hk: reseller_code
  product_hk: product_sku
  link_order_reseller_hk: [order_ref, reseller_code]
  link_order_line_hk: [order_ref, product_sku, line_no]
  order_line_reseller_hashdiff:
    is_hashdiff: true
    columns: [order_date, quantity, unit_price, discount_pct, currency_code]
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}
