
    
    

with child as (
    select order_hk as from_field
    from "lab"."dev_business_vault"."bridge_return_order_product"
    where order_hk is not null
),

parent as (
    select order_hk as to_field
    from "lab"."dev_raw_vault"."hub_order"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


