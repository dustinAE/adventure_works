
    
    

select
    territory_code as unique_field,
    count(*) as n_records

from "lab"."dev_staging"."stg_erp__territories"
where territory_code is not null
group by territory_code
having count(*) > 1


