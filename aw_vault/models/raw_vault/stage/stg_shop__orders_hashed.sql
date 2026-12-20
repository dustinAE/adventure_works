{%- set yaml_metadata -%}
source_model: stg_shop__orders
derived_columns:
  record_source: "!SHOP.ORDERS"
  load_datetime: _loaded_at
hashed_columns:
  order_hk: order_number
  web_account_hk: web_account_id
  link_order_account_hk: [order_number, web_account_id]

  order_shop_hashdiff:
    is_hashdiff: true
    columns: [sales_territory_key, currency_code, order_ts, payment_method, status]
  


{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}
