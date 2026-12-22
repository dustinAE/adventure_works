-- PIT không được trỏ tới phiên bản satellite từ tương lai (ldts > as_of_date).
-- Kiểm tra pit_customer (3 sat), pit_product (1 sat), pit_order (1 sat), pit_reseller (1 sat).
-- Ghost record (pk = 000…0) luôn có ldts = 1900-01-01 nên không bao giờ thoả "ldts > as_of_date":
-- không cần lọc ghost theo pk (pk là VARCHAR trên DuckDB nhưng BINARY trên Snowflake, so với chuỗi sẽ lỗi).

select 'pit_customer.profile' as pit, customer_hk as hub_hk, as_of_date, sat_customer_profile_ldts as ldts
from {{ ref('pit_customer') }}
where sat_customer_profile_ldts > as_of_date

union all

select 'pit_customer.email', customer_hk, as_of_date, sat_customer_email_ldts
from {{ ref('pit_customer') }}
where sat_customer_email_ldts > as_of_date

union all

select 'pit_customer.status', customer_hk, as_of_date, sat_customer_status_ldts
from {{ ref('pit_customer') }}
where sat_customer_status_ldts > as_of_date

union all

select 'pit_product.erp', product_hk, as_of_date, sat_product_erp_ldts
from {{ ref('pit_product') }}
where sat_product_erp_ldts > as_of_date

union all

select 'pit_order.shop', order_hk, as_of_date, sat_order_shop_ldts
from {{ ref('pit_order') }}
where sat_order_shop_ldts > as_of_date

union all

select 'pit_reseller.reseller', reseller_hk, as_of_date, sat_reseller_ldts
from {{ ref('pit_reseller') }}
where sat_reseller_ldts > as_of_date
