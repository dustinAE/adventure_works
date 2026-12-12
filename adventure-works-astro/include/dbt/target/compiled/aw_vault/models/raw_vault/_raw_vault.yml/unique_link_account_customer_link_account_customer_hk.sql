
    
    

select
    link_account_customer_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."link_account_customer"
where link_account_customer_hk is not null
group by link_account_customer_hk
having count(*) > 1


