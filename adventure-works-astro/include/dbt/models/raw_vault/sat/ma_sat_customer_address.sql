-- Multi-active satellite: một khách có nhiều địa chỉ cùng hiệu lực (home, billing, shipping).
-- Mỗi load_datetime là MỘT NHÓM hoàn chỉnh; đổi/thêm/bỏ một địa chỉ → chụp lại cả nhóm.
-- Khách bị xoá cứng không sinh dòng nào ở đây → xem sat_customer_status_tracking.
{{ automate_dv.ma_sat(
    src_pk = 'customer_hk',
    src_cdk = ['address_type'],
    src_hashdiff = 'customer_address_hashdiff',
    src_payload = ['address_line1', 'city', 'state_province', 'postal_code', 'country_code'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_crm__customer_addresses_hashed_latest'
) }}
