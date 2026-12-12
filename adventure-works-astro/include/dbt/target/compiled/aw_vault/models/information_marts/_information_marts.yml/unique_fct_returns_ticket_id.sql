
    
    

select
    ticket_id as unique_field,
    count(*) as n_records

from "lab"."dev_information_marts"."fct_returns"
where ticket_id is not null
group by ticket_id
having count(*) > 1


