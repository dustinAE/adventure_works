{{ automate_dv.sat(
    src_pk = 'return_ticket_hk',
    src_hashdiff = 'return_ticket_hashdiff',
    src_payload = ['quantity', 'reason', 'status', 'refund_amount', 'currency_code','created_at'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_rma__return_tickets_hashed'
) }}
