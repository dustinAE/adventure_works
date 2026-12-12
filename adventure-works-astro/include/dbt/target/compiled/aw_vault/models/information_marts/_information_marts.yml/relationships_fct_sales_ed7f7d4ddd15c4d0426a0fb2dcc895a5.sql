
    
    

with child as (
    select calendar_date as from_field
    from "lab"."dev_information_marts"."fct_sales"
    where calendar_date is not null
),

parent as (
    select calendar_date as to_field
    from "lab"."dev_information_marts"."dim_calendar"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null


