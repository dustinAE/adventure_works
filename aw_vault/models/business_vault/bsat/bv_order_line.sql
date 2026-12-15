with bridge_order_line_info as (
    select *
    from {{ ref('bridge_order_line') }}
), shop_orders_info as (
    select *
    from {{ ref('stg_shop__orders_hashed') }}
), shop_orders_line_info as (
    select *
    from {{ ref('stg_shop__order_lines_hashed') }}
), order_line_info as (
    select sli.order_number, sli.line_no, 'web' as  channel, order_ts as order_date, 
    NULL as customer_code, 
    from shop_orders_line_info sli
    left join shop_orders_info si using (order_hk)
)
, reseller_info as (
    select *
    from {{ ref('stg_reseller__resellers_hashed') }}
), reseller_line as (
    select *
    from {{ ref('stg_reseller__order_lines_hashed') }}
)
select * 
from bridge_order_line_info bi 








