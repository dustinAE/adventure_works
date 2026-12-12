
    
    

select
    link_reseller_territory_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."link_reseller_territory"
where link_reseller_territory_hk is not null
group by link_reseller_territory_hk
having count(*) > 1


