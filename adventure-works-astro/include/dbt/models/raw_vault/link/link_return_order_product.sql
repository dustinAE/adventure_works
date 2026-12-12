{{ automate_dv.link(
    src_pk = 'link_return_order_product_hk',
    src_fk = ['return_ticket_hk', 'order_hk', 'product_hk'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_rma__return_tickets_hashed']
) }}
