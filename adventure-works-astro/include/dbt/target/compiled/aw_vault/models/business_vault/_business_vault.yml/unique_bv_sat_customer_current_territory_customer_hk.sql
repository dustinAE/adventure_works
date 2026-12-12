
    
    

select
    customer_hk as unique_field,
    count(*) as n_records

from "lab"."dev_business_vault"."bv_sat_customer_current_territory"
where customer_hk is not null
group by customer_hk
having count(*) > 1


