
    
    

with all_values as (

    select
        status as value_field,
        count(*) as n_records

    from "lab"."dev_raw_vault"."sat_customer_status_tracking"
    group by status

)

select *
from all_values
where value_field not in (
    'I','D'
)


