
    
    

select
    web_account_id as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_web_account"
where web_account_id is not null
group by web_account_id
having count(*) > 1


