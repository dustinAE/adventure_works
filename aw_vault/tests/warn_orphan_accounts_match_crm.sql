-- tests/warn_orphan_accounts_match_crm.sql
{{ config(severity='warn') }}

with acc as (
    select
        web_account_id,
        regexp_replace(lower(trim(email)), '[+][^@]*@', '@') as email_norm
    from {{ ref('stg_shop__accounts') }}
    where crm_customer_code is null
),
crm as (
    select distinct customer_code, lower(trim(email)) as email
    from {{ ref('stg_crm__customers') }}
)
select acc.web_account_id, crm.customer_code, acc.email_norm
from acc
join crm on crm.email = acc.email_norm