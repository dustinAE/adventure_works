{%- set yaml_metadata -%}
source_model: stg_wms__shipment_events
derived_columns:
  record_source: "!WMS.SHIPMENT_EVENTS"
  load_datetime: _loaded_at
  order_number: order_ref               # alias để hub_order nhận
hashed_columns:
  order_hk: order_ref
  link_shipment_event_hk: [event_id, order_ref]   # sự kiện không đổi → non-historized link
{%- endset -%}

{% set metadata_dict = fromyaml(yaml_metadata) %}

{{ automate_dv.stage(include_source_columns=true,
                     source_model=metadata_dict['source_model'],
                     derived_columns=metadata_dict['derived_columns'],
                     null_columns=none,
                     hashed_columns=metadata_dict['hashed_columns'],
                     ranked_columns=none) }}
