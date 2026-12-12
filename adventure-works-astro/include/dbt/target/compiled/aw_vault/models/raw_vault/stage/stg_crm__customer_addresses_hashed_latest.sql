-- Chỉ bản chụp địa chỉ MỚI NHẤT. Dùng cho ma_sat_customer_address.
--
-- ma_sat so "cả nhóm" địa chỉ của khách trong staging với nhóm mới nhất đã lưu (đếm số dòng distinct).
-- Nếu staging chứa nhiều extract, nhóm = hợp của mọi ngày → số dòng không khớp → chèn lại cả các nhóm cũ.
-- ma_sat không có apply_source_filter như sat thường, nên phải lọc ở đây.
select *
from "lab"."dev_raw_vault"."stg_crm__customer_addresses_hashed"
where load_datetime = (select max(load_datetime) from "lab"."dev_raw_vault"."stg_crm__customer_addresses_hashed")