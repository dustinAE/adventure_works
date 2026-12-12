
    
    

with all_values as (

    select
        status as value_field,
        count(*) as n_records

    from "lab"."dev_business_vault"."bridge_return_order_product"
    group by status

)

select *
from all_values
where value_field not in (
    'requested','approved','rejected','refunded'
)


