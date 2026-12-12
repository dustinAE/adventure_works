-- Reference table: tỷ giá USD → CAD/EUR/GBP/AUD, chỉ ngày làm việc.
-- Dùng khoá tự nhiên (không hash): dữ liệu tham chiếu không cần hub.
-- Quy tắc "ngày làm việc gần nhất ≤ ngày cần quy đổi" là soft rule → đặt ở business vault, không ở đây.
{{ automate_dv.ref_table(
    src_pk = 'fx_rate_key',
    src_extra_columns = ['rate_date', 'base_currency', 'quote_currency', 'units_per_usd'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_ref__fx_rates_hashed'
) }}
