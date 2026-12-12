





with validation_errors as (

    select
        order_ref, line_no, _file_name
    from "lab"."dev_staging"."stg_reseller__order_lines"
    group by order_ref, line_no, _file_name
    having count(*) > 1

)

select *
from validation_errors


