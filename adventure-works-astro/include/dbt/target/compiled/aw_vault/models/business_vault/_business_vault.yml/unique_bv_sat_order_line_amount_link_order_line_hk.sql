
    
    

select
    link_order_line_hk as unique_field,
    count(*) as n_records

from "lab"."dev_business_vault"."bv_sat_order_line_amount"
where link_order_line_hk is not null
group by link_order_line_hk
having count(*) > 1


