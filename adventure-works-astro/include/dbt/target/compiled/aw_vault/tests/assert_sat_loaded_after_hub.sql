-- Satellite không được có load_datetime sớm hơn hub cha.
-- Nếu vi phạm → thứ tự nạp bị sai hoặc dữ liệu nguồn không nhất quán.

select 'sat_customer_profile' as satellite, s.customer_hk, s.load_datetime as sat_ldts, h.load_datetime as hub_ldts
from "lab"."dev_raw_vault"."sat_customer_profile" s
inner join "lab"."dev_raw_vault"."hub_customer" h on s.customer_hk = h.customer_hk
where s.load_datetime < h.load_datetime

union all

select 'sat_product_erp', s.product_hk, s.load_datetime, h.load_datetime
from "lab"."dev_raw_vault"."sat_product_erp" s
inner join "lab"."dev_raw_vault"."hub_product" h on s.product_hk = h.product_hk
where s.load_datetime < h.load_datetime

union all

select 'sat_order_shop', s.order_hk, s.load_datetime, h.load_datetime
from "lab"."dev_raw_vault"."sat_order_shop" s
inner join "lab"."dev_raw_vault"."hub_order" h on s.order_hk = h.order_hk
where s.load_datetime < h.load_datetime

union all

select 'sat_reseller', s.reseller_hk, s.load_datetime, h.load_datetime
from "lab"."dev_raw_vault"."sat_reseller" s
inner join "lab"."dev_raw_vault"."hub_reseller" h on s.reseller_hk = h.reseller_hk
where s.load_datetime < h.load_datetime

union all

select 'sat_territory_erp', s.territory_hk, s.load_datetime, h.load_datetime
from "lab"."dev_raw_vault"."sat_territory_erp" s
inner join "lab"."dev_raw_vault"."hub_territory" h on s.territory_hk = h.territory_hk
where s.load_datetime < h.load_datetime