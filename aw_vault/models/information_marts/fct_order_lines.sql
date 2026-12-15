

with tmp as (
select *
from {{ ref('bridge_order_line') }}
)
select *
from {{ ref('hub_order') }}











