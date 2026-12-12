
    
    

select
    calendar_date as unique_field,
    count(*) as n_records

from "lab"."dev_information_marts"."dim_calendar"
where calendar_date is not null
group by calendar_date
having count(*) > 1


