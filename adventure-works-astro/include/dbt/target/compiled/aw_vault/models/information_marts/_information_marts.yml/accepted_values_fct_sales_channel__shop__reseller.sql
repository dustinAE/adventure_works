
    
    

with all_values as (

    select
        channel as value_field,
        count(*) as n_records

    from "lab"."dev_information_marts"."fct_sales"
    group by channel

)

select *
from all_values
where value_field not in (
    'shop','reseller'
)


