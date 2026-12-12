





with validation_errors as (

    select
        order_number, line_no, _loaded_at
    from "lab"."dev_staging"."stg_shop__order_lines"
    group by order_number, line_no, _loaded_at
    having count(*) > 1

)

select *
from validation_errors


