
    
    

with all_values as (

    select
        gender as value_field,
        count(*) as n_records

    from "lab"."dev_information_marts"."dim_customer"
    group by gender

)

select *
from all_values
where value_field not in (
    'M','F'
)


