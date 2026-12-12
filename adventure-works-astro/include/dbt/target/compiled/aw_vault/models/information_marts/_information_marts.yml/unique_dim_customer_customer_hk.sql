
    
    

select
    customer_hk as unique_field,
    count(*) as n_records

from "lab"."dev_information_marts"."dim_customer"
where customer_hk is not null
group by customer_hk
having count(*) > 1


