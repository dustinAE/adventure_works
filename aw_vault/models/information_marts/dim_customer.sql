-- Dimension: customer current state.
-- Nguồn: pit_customer → join profile, email, status + territory + home address.

with current_pit as (
    select *
    from {{ ref('pit_customer') }}
    where as_of_date = (select max(as_of_date) from {{ ref('pit_customer') }})
      -- bỏ ghost record (chưa có profile). Lọc theo LDTS = 1900-01-01 thay vì PK = '000…0':
      -- hash key là VARCHAR trên DuckDB nhưng BINARY(16) trên Snowflake, còn LDTS là timestamp ở cả 2 nơi.
      and sat_customer_profile_LDTS > cast('1900-01-01' as timestamp)
),

profile as (
    select
        cp.customer_hk,
        sp.title,
        sp.first_name,
        sp.last_name,
        sp.birth_date,
        sp.gender
    from current_pit as cp
    inner join {{ ref('sat_customer_profile') }} as sp
        on  cp.sat_customer_profile_PK   = sp.customer_hk
        and cp.sat_customer_profile_LDTS = sp.load_datetime
),

email as (
    select
        cp.customer_hk,
        se.email
    from current_pit as cp
    inner join {{ ref('sat_customer_email') }} as se
        on  cp.sat_customer_email_PK   = se.customer_hk
        and cp.sat_customer_email_LDTS = se.load_datetime
),

status as (
    select
        cp.customer_hk,
        ss.marital_status,
        ss.annual_income,
        ss.total_children,
        ss.education_level,
        ss.occupation,
        ss.home_owner
    from current_pit as cp
    inner join {{ ref('sat_customer_status') }} as ss
        on  cp.sat_customer_status_PK   = ss.customer_hk
        and cp.sat_customer_status_LDTS = ss.load_datetime
),

home_address as (
    select
        ma.customer_hk,
        ma.address_line1,
        ma.city,
        ma.state_province,
        ma.postal_code,
        ma.country_code
    from {{ ref('ma_sat_customer_address') }} as ma
    where ma.address_type = 'home'
      and ma.load_datetime = (
          select max(ma2.load_datetime)
          from {{ ref('ma_sat_customer_address') }} as ma2
          where ma2.customer_hk   = ma.customer_hk
            and ma2.address_type  = 'home'
      )
)
, result as (
select
    hc.customer_hk,
    hc.customer_code,
    p.title,
    p.first_name,
    p.last_name,
    p.birth_date,
    p.gender,
    e.email,
    s.marital_status,
    s.annual_income,
    s.total_children,
    s.education_level,
    s.occupation,
    s.home_owner,
    ct.territory_code,
    ct.region,
    ct.country          as territory_country,
    ct.continent,
    ha.address_line1,
    ha.city,
    ha.state_province,
    ha.postal_code,
    ha.country_code
from {{ ref('hub_customer') }}                        as hc
inner join profile                                    as p   on hc.customer_hk = p.customer_hk
left join email                                       as e   on hc.customer_hk = e.customer_hk
left join status                                      as s   on hc.customer_hk = s.customer_hk
left join {{ ref('bv_sat_customer_current_territory') }} as ct on hc.customer_hk = ct.customer_hk
left join home_address                                as ha  on hc.customer_hk = ha.customer_hk
)
, latest_status as (
    select customer_hk, status
    from {{ ref('sat_customer_status_tracking') }}
    qualify row_number() over(
        partition by customer_hk order by load_datetime desc
    ) = 1
)
select r.*, 
case
    when ls.status ='D' then true
    else false
end as is_deleted
from result r 
join latest_status ls on r.customer_hk = ls.customer_hk











