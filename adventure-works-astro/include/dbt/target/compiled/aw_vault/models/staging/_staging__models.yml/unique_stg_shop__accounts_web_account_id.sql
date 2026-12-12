
    
    

select
    web_account_id as unique_field,
    count(*) as n_records

from "lab"."dev_staging"."stg_shop__accounts"
where web_account_id is not null
group by web_account_id
having count(*) > 1


