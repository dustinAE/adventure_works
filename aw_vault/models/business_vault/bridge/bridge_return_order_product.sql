with return_tickets as (
    select *
    from {{ ref('hub_return_ticket') }}
), link_return_order_product as (
    select 
        link_return_order_product_hk,
        return_ticket_hk,
        order_hk,
        product_hk
    from {{ ref('link_return_order_product') }}

),
sat_return_ticket as(
    select 
        return_ticket_hk,
        quantity,
        reason,
        status,
        refund_amount,
        currency_code,
        updated_at,
        load_datetime
    from {{ ref('sat_return_ticket') }}
    where load_datetime = (
        select 
            max(load_datetime)
        from {{ ref('sat_return_ticket') }} as srt2
        where sat_return_ticket.return_ticket_hk = srt2.return_ticket_hk
    )

)
select
    rt.return_ticket_hk,
    l.order_hk,
    l.product_hk,
    l.link_return_order_product_hk,
    srt.quantity,
    srt.reason,
    srt.status,
    srt.refund_amount,
    srt.currency_code,
    srt.updated_at,
    srt.load_datetime
from return_tickets          as rt
left join link_return_order_product           as l
    on rt.return_ticket_hk = l.return_ticket_hk
left join sat_return_ticket             as srt
    on rt.return_ticket_hk = srt.return_ticket_hk