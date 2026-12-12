-- Chỉ bản chụp CRM MỚI NHẤT. Dùng cho eff_sat_customer_territory.
--
-- Vì sao không dùng thẳng stg_crm__customers_hashed (chứa mọi extract từ ngày 0)?
-- eff_sat (is_auto_end_dating) đóng quan hệ cũ khi "không còn dòng nào trong staging mang quan hệ đó".
-- Nếu staging còn extract cũ thì quan hệ cũ (khách, FR) vẫn xuất hiện → không bao giờ bị đóng.
--
-- Đánh đổi: vault chỉ thấy bản chụp của ngày build. Bỏ build một ngày → mất thay đổi xảy ra rồi
-- đảo ngược trong ngày đó. replay.sh build đủ mọi ngày nên không gặp.
select *
from "lab"."dev_raw_vault"."stg_crm__customers_hashed"
where load_datetime = (select max(load_datetime) from "lab"."dev_raw_vault"."stg_crm__customers_hashed")