
    
    

select
    fx_rate_key as unique_field,
    count(*) as n_records

from "lab"."dev_raw_vault"."ref_fx_rates"
where fx_rate_key is not null
group by fx_rate_key
having count(*) > 1


