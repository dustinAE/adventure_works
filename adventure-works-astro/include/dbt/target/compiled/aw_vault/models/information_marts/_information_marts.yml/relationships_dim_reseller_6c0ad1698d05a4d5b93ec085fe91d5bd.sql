
    
    

with child as (
    select territory_hk as from_field
    from "lab"."dev_information_marts"."dim_reseller"
    where territory_hk is not null
),

parent as (
    select territory_hk as to_field
    from "lab"."dev_information_marts"."dim_territory"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


