
    
    

with child as (
    select reseller_hk as from_field
    from "lab"."dev_raw_vault"."link_reseller_territory"
    where reseller_hk is not null
),

parent as (
    select reseller_hk as to_field
    from "lab"."dev_raw_vault"."hub_reseller"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


