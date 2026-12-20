


with web_account_laster as (
    select  
        web_account_hk,
        nullif(crm_customer_code, '') as crm_customer_code
    from {{ ref('sat_web_account_shop') }}
    qualify row_number() over(partition by web_account_hk 
    order by load_datetime desc) = 1
)
, shop_party as (
    select
        lac.order_hk,
        'web' as channel,
        coalesce(master.crm_customer_code, wa.crm_customer_code) as customer_code,
        cast(null as varchar) as reseller_code
    from {{ ref('link_order_account') }} as lac
    left join {{ ref('sal_web_account') }} as sal
        on sal.web_account_hk = lac.web_account_hk
    left join web_account_laster as wa
        on wa.web_account_hk = lac.web_account_hk
    left join web_account_laster as master
        on master.web_account_hk = sal.master_web_account_hk
),
reseller_party  as (
    select distinct
        lor.order_hk,
        'reseller'                  as channel,
        cast(null as varchar)       as customer_code,
        hr.reseller_code
    from {{ ref('link_order_reseller') }} as lor
    inner join {{ ref('hub_reseller') }}  as hr
        using (reseller_hk)
)

select * from shop_party
union all
select * from reseller_party
