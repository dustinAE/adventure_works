
    
    

select
    territory_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_territory"
where territory_hk is not null
group by territory_hk
having count(*) > 1


