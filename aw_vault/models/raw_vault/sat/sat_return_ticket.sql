-- updated_at: thời điểm ticket đổi trạng thái (vd. ngày hoàn tiền); F4 cần để quy đổi tỷ giá theo ngày hoàn.
-- Không đưa vào hashdiff: updated_at đổi cùng status, nên mỗi lần status đổi đã có phiên bản mới mang updated_at mới.
{{ automate_dv.sat(
    src_pk = 'return_ticket_hk',
    src_hashdiff = 'return_ticket_hashdiff',
    src_payload = ['quantity', 'reason', 'status', 'refund_amount', 'currency_code', 'created_at', 'updated_at'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_rma__return_tickets_hashed'
) }}
