-- Dimension: calendar date.
-- Nguồn: stg_ref__calendar, derive các thành phần ngày.

select
    calendar_date,
    extract(year from calendar_date)    as year,
    extract(month from calendar_date)   as month,
    extract(day from calendar_date)     as day,
    extract(quarter from calendar_date) as quarter,
    extract(dow from calendar_date)     as day_of_week,
    case extract(dow from calendar_date)
        when 0 then 'Sunday'
        when 1 then 'Monday'
        when 2 then 'Tuesday'
        when 3 then 'Wednesday'
        when 4 then 'Thursday'
        when 5 then 'Friday'
        when 6 then 'Saturday'
    end                                 as day_name,
    case when extract(dow from calendar_date) in (0, 6)
         then true else false
    end                                 as is_weekend
from "lab"."dev_staging"."stg_ref__calendar"