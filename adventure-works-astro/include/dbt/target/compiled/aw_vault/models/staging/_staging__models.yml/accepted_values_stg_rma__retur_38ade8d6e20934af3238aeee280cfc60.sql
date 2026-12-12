
    
    

with all_values as (

    select
        status as value_field,
        count(*) as n_records

    from "lab"."dev_staging"."stg_rma__return_tickets"
    group by status

)

select *
from all_values
where value_field not in (
    'requested','approved','rejected','refunded'
)


