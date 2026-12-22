{{ config(severity='warn') }}

select
    regexp_replace(lower(trim(email)), '[+][^@]*@', '@') as email_norm,
    count(*)                                             as n_accounts,
    min(web_account_id)                                  as account_1,
    max(web_account_id)                                  as account_2
from {{ ref('stg_shop__accounts') }}
where email is not null
group by 1
having count(*) > 1