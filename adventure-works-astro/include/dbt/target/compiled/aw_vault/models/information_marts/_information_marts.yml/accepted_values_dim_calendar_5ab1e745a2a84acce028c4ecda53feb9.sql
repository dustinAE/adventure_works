
    
    

with all_values as (

    select
        day_name as value_field,
        count(*) as n_records

    from "lab"."dev_information_marts"."dim_calendar"
    group by day_name

)

select *
from all_values
where value_field not in (
    'Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'
)


