
    
    

with child as (
    select link_customer_territory_hk as from_field
    from "lab"."dev_raw_vault"."eff_sat_customer_territory"
    where link_customer_territory_hk is not null
),

parent as (
    select link_customer_territory_hk as to_field
    from "lab"."dev_raw_vault"."link_customer_territory"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


