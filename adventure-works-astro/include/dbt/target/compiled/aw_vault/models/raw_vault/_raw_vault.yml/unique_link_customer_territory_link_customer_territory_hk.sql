
    
    

select
    link_customer_territory_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."link_customer_territory"
where link_customer_territory_hk is not null
group by link_customer_territory_hk
having count(*) > 1


