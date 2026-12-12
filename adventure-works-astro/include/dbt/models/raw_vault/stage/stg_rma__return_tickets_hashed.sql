{%- set yaml_metadata -%}
source_model: stg_rma__return_tickets
derived_columns:
  record_source: "!RMA.RETURN_TICKETS"
  load_datetime: _loaded_at
hashed_columns:
  return_ticket_hk: ticket_id
  order_hk: order_number
  product_hk: product_sku
  link_return_order_product_hk: [ticket_id, order_number, product_sku]
  return_ticket_hashdiff:
    is_hashdiff: true
    columns: [quantity, reason, status, refund_amount, currency_code, created_at]
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}
