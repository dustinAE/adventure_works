
    
    

select
    return_ticket_hk as unique_field,
    count(*) as n_records

from "lab"."dev_information_marts"."fct_returns"
where return_ticket_hk is not null
group by return_ticket_hk
having count(*) > 1


