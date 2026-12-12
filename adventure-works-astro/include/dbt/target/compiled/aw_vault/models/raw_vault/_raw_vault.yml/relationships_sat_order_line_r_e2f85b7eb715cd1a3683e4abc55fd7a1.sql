
    
    

with child as (
    select link_order_line_hk as from_field
    from "lab"."dev_raw_vault"."sat_order_line_reseller"
    where link_order_line_hk is not null
),

parent as (
    select link_order_line_hk as to_field
    from "lab"."dev_raw_vault"."link_order_line"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


