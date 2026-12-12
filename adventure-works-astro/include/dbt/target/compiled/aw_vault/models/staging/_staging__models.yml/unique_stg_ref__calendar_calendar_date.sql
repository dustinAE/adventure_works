
    
    

select
    calendar_date as unique_field,
    count(*) as n_records

from "lab"."dev_staging"."stg_ref__calendar"
where calendar_date is not null
group by calendar_date
having count(*) > 1


