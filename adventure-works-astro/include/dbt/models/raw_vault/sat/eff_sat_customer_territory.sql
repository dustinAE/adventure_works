-- Effectivity satellite trên link_customer_territory. Driving key = khách:
-- mỗi khách chỉ có MỘT territory mở; khi territory đổi, quan hệ cũ được đóng (end_date) và quan hệ mới mở.
{{ config(meta={'is_auto_end_dating': true}) }}

{{ automate_dv.eff_sat(
    src_pk = 'link_customer_territory_hk',
    src_dfk = ['customer_hk'],
    src_sfk = ['territory_hk'],
    src_start_date = 'start_date',
    src_end_date = 'end_date',
    src_eff = 'effective_from',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_crm__customers_hashed_latest'
) }}
