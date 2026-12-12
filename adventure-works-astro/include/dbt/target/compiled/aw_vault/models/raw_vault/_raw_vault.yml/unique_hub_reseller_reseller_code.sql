
    
    

select
    reseller_code as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_reseller"
where reseller_code is not null
group by reseller_code
having count(*) > 1


