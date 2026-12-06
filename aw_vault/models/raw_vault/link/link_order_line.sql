-- line_no là dependent child key: nằm trong hash của link (order + product + line_no)
-- và được giữ lại thành cột qua src_extra_columns.
{{ automate_dv.link(
    src_pk = 'link_order_line_hk',
    src_fk = ['order_hk', 'product_hk'],
    src_extra_columns = ['line_no'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = ['stg_shop__order_lines_hashed', 'stg_reseller__order_lines_hashed']
) }}
