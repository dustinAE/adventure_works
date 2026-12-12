-- Effectivity satellite trên link_reseller_territory. Driving key = đại lý.
-- start/end lấy theo territory_effective_from của nguồn (ngày hiệu lực nghiệp vụ, có thể lùi về trước ngày nạp),
-- nên F1 tra được "territory của đại lý TẠI NGÀY ĐẶT".
-- reseller.resellers là bảng ghi đè (1 dòng / đại lý) nên staging đã là bản mới nhất, không cần lọc.
{{ config(meta={'is_auto_end_dating': true}) }}

{{ automate_dv.eff_sat(
    src_pk = 'link_reseller_territory_hk',
    src_dfk = ['reseller_hk'],
    src_sfk = ['territory_hk'],
    src_start_date = 'start_date',
    src_end_date = 'end_date',
    src_eff = 'effective_from',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_reseller__resellers_hashed'
) }}
