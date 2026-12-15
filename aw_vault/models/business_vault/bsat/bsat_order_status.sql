
{# remember add test this model  #}


with sat_order_shop_info as (
    select
        order_hk,
        load_datetime,
        status                      as order_status,
        status = 'cancelled'        as is_cancelled,
        record_source
    from {{ ref('sat_order_shop') }}
    qualify row_number() over(partition by 
    order_hk order by load_datetime desc) = 1
)

select *
from sat_order_shop_info





















