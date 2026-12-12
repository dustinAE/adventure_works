
    
    

select
    reseller_hk as unique_field,
    count(*) as n_records

from "lab"."dev_information_marts"."dim_reseller"
where reseller_hk is not null
group by reseller_hk
having count(*) > 1


