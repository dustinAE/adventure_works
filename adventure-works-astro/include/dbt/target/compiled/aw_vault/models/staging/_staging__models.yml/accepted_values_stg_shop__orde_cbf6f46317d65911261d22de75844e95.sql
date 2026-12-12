
    
    

with all_values as (

    select
        status as value_field,
        count(*) as n_records

    from "lab"."dev_staging"."stg_shop__orders"
    group by status

)

select *
from all_values
where value_field not in (
    'placed','paid','shipped','delivered','cancelled'
)


