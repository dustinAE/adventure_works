
    
    

select
    web_account_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_web_account"
where web_account_hk is not null
group by web_account_hk
having count(*) > 1


