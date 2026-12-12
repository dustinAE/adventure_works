
    
    

with child as (
    select customer_hk as from_field
    from "lab"."dev_business_vault"."bv_sat_customer_current_territory"
    where customer_hk is not null
),

parent as (
    select customer_hk as to_field
    from "lab"."dev_raw_vault"."hub_customer"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


