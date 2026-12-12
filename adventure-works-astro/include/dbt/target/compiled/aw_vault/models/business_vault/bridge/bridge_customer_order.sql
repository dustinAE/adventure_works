with customers as (
    select customer_hk
    from "lab"."dev_raw_vault"."hub_customer"
), acct_cust as (
    select
        link_account_customer_hk,
        customer_hk,
        web_account_hk
    from "lab"."dev_raw_vault"."link_account_customer"
), order_acct as (
    select
        link_order_account_hk,
        web_account_hk,
        order_hk
    from "lab"."dev_raw_vault"."link_order_account"
)
select
    c.customer_hk,
    ac.web_account_hk,
    oa.order_hk,
    ac.link_account_customer_hk,
    oa.link_order_account_hk
from customers            as c
join acct_cust            as ac
    on c.customer_hk = ac.customer_hk
join order_acct           as oa
    on ac.web_account_hk = oa.web_account_hk