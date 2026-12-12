
    
    

select
    ticket_id as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."hub_return_ticket"
where ticket_id is not null
group by ticket_id
having count(*) > 1


