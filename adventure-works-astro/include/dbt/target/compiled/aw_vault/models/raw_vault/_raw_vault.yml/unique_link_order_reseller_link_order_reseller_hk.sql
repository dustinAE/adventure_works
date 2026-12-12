
    
    

select
    link_order_reseller_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."link_order_reseller"
where link_order_reseller_hk is not null
group by link_order_reseller_hk
having count(*) > 1


