
    
    

with child as (
    select web_account_hk as from_field
    from "lab"."dev_business_vault"."bridge_customer_order"
    where web_account_hk is not null
),

parent as (
    select web_account_hk as to_field
    from "lab"."dev_raw_vault"."hub_web_account"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


