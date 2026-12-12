{{ automate_dv.hub(
    src_pk = 'return_ticket_hk',
    src_nk = 'ticket_id',
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_rma__return_tickets_hashed']
) }}
