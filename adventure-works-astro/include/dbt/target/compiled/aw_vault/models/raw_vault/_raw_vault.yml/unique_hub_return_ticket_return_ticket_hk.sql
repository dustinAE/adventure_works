
    
    

select
    return_ticket_hk as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_return_ticket"
where return_ticket_hk is not null
group by return_ticket_hk
having count(*) > 1


