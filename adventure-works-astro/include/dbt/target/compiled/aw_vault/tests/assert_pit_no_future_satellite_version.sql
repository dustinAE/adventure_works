-- PIT không được trỏ tới phiên bản satellite từ tương lai (ldts > as_of_date).
-- Kiểm tra pit_customer (3 sat), pit_product (1 sat), pit_order (1 sat), pit_reseller (1 sat).

select 'pit_customer.profile' as pit, customer_hk as hub_hk, as_of_date, sat_customer_profile_ldts as ldts
from "lab"."dev_business_vault"."pit_customer"
where sat_customer_profile_ldts > as_of_date
  and sat_customer_profile_pk != repeat('0', 32)

union all

select 'pit_customer.email', customer_hk, as_of_date, sat_customer_email_ldts
from "lab"."dev_business_vault"."pit_customer"
where sat_customer_email_ldts > as_of_date
  and sat_customer_email_pk != repeat('0', 32)

union all

select 'pit_customer.status', customer_hk, as_of_date, sat_customer_status_ldts
from "lab"."dev_business_vault"."pit_customer"
where sat_customer_status_ldts > as_of_date
  and sat_customer_status_pk != repeat('0', 32)

union all

select 'pit_product.erp', product_hk, as_of_date, sat_product_erp_ldts
from "lab"."dev_business_vault"."pit_product"
where sat_product_erp_ldts > as_of_date
  and sat_product_erp_pk != repeat('0', 32)

union all

select 'pit_order.shop', order_hk, as_of_date, sat_order_shop_ldts
from "lab"."dev_business_vault"."pit_order"
where sat_order_shop_ldts > as_of_date
  and sat_order_shop_pk != repeat('0', 32)

union all

select 'pit_reseller.reseller', reseller_hk, as_of_date, sat_reseller_ldts
from "lab"."dev_business_vault"."pit_reseller"
where sat_reseller_ldts > as_of_date
  and sat_reseller_pk != repeat('0', 32)