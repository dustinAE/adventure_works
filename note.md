# Adventure Works — Data Vault 2.0 Notes

## Tổng quan kiến trúc

```
Source (7 hệ thống)
  ↓  source()
Staging (trim, lower, rename — làm sạch)
  ↓  ref() trong automate_dv.stage()
Stage / Hashed (hash key, hashdiff, record_source, load_datetime)
  ↓  ref()
Raw Vault (Hub / Link / Sat — insert-only, incremental)
  ↓  ref()
Business Vault (PIT, Bridge, soft rules)
  ↓  ref()
Information Marts (star schema)
```

---

## 1. Sources (7 hệ thống)

| Source   | Schema   | Kiểu nạp                       | Bảng                              |
|----------|----------|---------------------------------|-----------------------------------|
| ERP      | erp      | Ghi đè (overwrite)              | products, product_subcategories, product_categories, territories, sku_changes |
| CRM      | crm      | Append (extract đầy đủ mỗi ngày)| customers, customer_addresses     |
| Shop     | shop     | Ghi đè (orders, accounts) + Append (order_lines) | accounts, orders, order_lines |
| Reseller | reseller | File tuần (trễ tới 7 ngày)      | resellers, order_lines            |
| WMS      | wms      | Log sự kiện, at-least-once      | shipment_events                   |
| RMA      | rma      | Ghi đè                          | return_tickets                    |
| Ref      | ref      | Tham chiếu                      | fx_rates, calendar                |

Mọi bảng có `_loaded_at` = thời điểm connector nạp dòng đó.

---

## 2. Staging → Stage: logic chuyển đổi

### Staging (`models/staging/`)
- Materialized: **view**
- Chỉ làm **hard rules**: `TRIM()`, `LOWER()`, ép kiểu, đổi tên
- CRM có **watermark filter** (chỉ lấy batch `_loaded_at > max(load_datetime)` từ satellite) vì nguồn append

### Stage (`models/raw_vault/stage/`)
- Materialized: **view**
- Gọi macro `automate_dv.stage()` với YAML metadata để tạo:

| Loại cột         | Mục đích                                        | Ví dụ                                        |
|-------------------|-------------------------------------------------|----------------------------------------------|
| Hash Key (HK)     | PK cho Hub                                      | `customer_hk = MD5(customer_code)`           |
| Link Hash Key     | PK cho Link                                     | `link_customer_territory_hk = MD5(customer_code ‖ territory_code)` |
| Hashdiff          | Satellite dùng để phát hiện thay đổi            | `customer_profile_hashdiff = MD5(title ‖ first_name ‖ ...)` |
| Derived columns   | Metadata bắt buộc Data Vault                    | `record_source`, `load_datetime`, `effective_from` |

---

## 3. Hubs (7 Hub)

| Hub              | Business Key       | Nguồn (stage hashed)                                          |
|------------------|--------------------|----------------------------------------------------------------|
| hub_customer     | customer_code      | stg_crm__customers, stg_shop__accounts                        |
| hub_web_account  | web_account_id     | stg_shop__accounts, stg_shop__orders                          |
| hub_product      | product_sku        | stg_erp__products, stg_shop__order_lines, stg_reseller__order_lines, stg_rma__return_tickets |
| hub_order        | order_number       | stg_shop__orders, stg_shop__order_lines, stg_reseller__order_lines, stg_wms__shipment_events, stg_rma__return_tickets |
| hub_reseller     | reseller_code      | stg_reseller__resellers, stg_reseller__order_lines            |
| hub_territory    | territory_code     | stg_erp__territories, stg_crm__customers, stg_reseller__resellers |
| hub_return_ticket| ticket_id          | stg_rma__return_tickets                                       |

---

## 4. Links — 4 loại

### 4a. Standard Link (7 cái) — `automate_dv.link()`

Ghi nhận quan hệ M:N giữa 2+ Hub. Insert-only.

| Link                       | Nối Hub nào                       | Nguồn                      | Ý nghĩa nghiệp vụ                       |
|----------------------------|-----------------------------------|-----------------------------|------------------------------------------|
| link_account_customer      | web_account ↔ customer            | Shop accounts               | Tài khoản web thuộc khách nào            |
| link_customer_territory    | customer ↔ territory              | CRM customers               | Khách thuộc vùng bán hàng nào            |
| link_order_account         | order ↔ web_account               | Shop orders                 | Đơn hàng do tài khoản nào đặt           |
| link_order_line            | order ↔ product (+line_no)        | Shop + Reseller order_lines | Dòng đơn hàng: đơn nào, sản phẩm nào    |
| link_order_reseller        | order ↔ reseller                  | Reseller order_lines        | Đơn đại lý thuộc đại lý nào             |
| link_reseller_territory    | reseller ↔ territory              | Reseller resellers          | Đại lý thuộc vùng nào                   |
| link_return_order_product  | return_ticket ↔ order ↔ product   | RMA return_tickets          | Phiếu trả: ticket nào, đơn nào, SP nào  |

### 4b. Non-Historized Link (1 cái) — `automate_dv.nh_link()`

Sự kiện **bất biến** — payload nằm luôn trong link, không cần satellite.

| Link                    | FK       | Payload                                           | Nguồn               |
|-------------------------|----------|----------------------------------------------------|----------------------|
| nh_link_shipment_event  | order_hk | event_id, event_type, event_ts, warehouse_code, carrier | WMS shipment_events |

**Khi nào dùng:** sự kiện phát sinh xong không bao giờ thay đổi (shipped, picked, delivered...).

### 4c. Same-As Link — SAL (1 cái) — `automate_dv.link()` (2 FK trỏ cùng 1 Hub)

Liên kết **2 instance của cùng 1 Hub** khi business key thay đổi.

| Link         | FK                       | Nguồn              | Ý nghĩa                              |
|--------------|--------------------------|---------------------|---------------------------------------|
| sal_product  | product_hk ↔ new_product_hk | ERP sku_changes  | SKU cũ → SKU mới (cùng hub_product)  |

**Khi nào dùng:** entity đổi mã nhận dạng (đổi SKU, đổi mã khách...) nhưng thực chất vẫn là 1.

### 4d. Multi-Active Link — Không có trong project

automate_dv hỗ trợ `ma_link()` nhưng project này không sử dụng.

---

## 5. Satellites — 5 loại

### 5a. Standard Satellite (9 cái) — `automate_dv.sat()`

Lưu lịch sử thay đổi thuộc tính. Dùng **hashdiff** để phát hiện thay đổi — chỉ insert khi hash thay đổi.

| Satellite              | Cha (Hub/Link)         | Hashdiff gồm                                       | Payload                                                       |
|------------------------|------------------------|-----------------------------------------------------|---------------------------------------------------------------|
| sat_customer_profile   | hub_customer (HK)      | title, first_name, last_name, birth_date, gender    | title, first_name, last_name, birth_date, gender              |
| sat_customer_status    | hub_customer (HK)      | marital_status, annual_income, total_children, education_level, occupation, home_owner | (cùng hashdiff) |
| sat_customer_email     | hub_customer (HK)      | email                                               | email                                                         |
| sat_web_account_shop   | hub_web_account (HK)   | email, display_name, crm_customer_code, account_status | (cùng hashdiff)                                           |
| sat_product_erp        | hub_product (HK)       | product_key, product_name, model_name, ... cost, price | (cùng hashdiff)                                           |
| sat_territory_erp      | hub_territory (HK)     | sales_territory_key, region, country, continent, currency_code | (cùng hashdiff)                                     |
| sat_reseller           | hub_reseller (HK)      | reseller_name, business_type, joined_date            | (cùng hashdiff)                                              |
| sat_order_shop         | hub_order (HK)         | sales_territory_key, currency_code, order_ts, payment_method, status | (cùng hashdiff)                                |
| sat_return_ticket      | hub_return_ticket (HK) | quantity, reason, status, refund_amount, currency_code | (cùng hashdiff)                                            |

**Lưu ý**: sat_order_line_shop và sat_order_line_reseller gắn vào **Link** (link_order_line_hk), không phải Hub:

| Satellite               | Cha (Link)              | Payload                                            |
|-------------------------|--------------------------|-----------------------------------------------------|
| sat_order_line_shop     | link_order_line (LHK)    | quantity, unit_price                                |
| sat_order_line_reseller | link_order_line (LHK)    | order_date, quantity, unit_price, discount_pct, currency_code |

### 5b. Multi-Active Satellite (1 cái) — `automate_dv.ma_sat()`

1 entity có **nhiều instance cùng hiệu lực** (phân biệt bằng child dependent key).

| Satellite              | Cha             | CDK           | Payload                                       |
|------------------------|-----------------|---------------|-----------------------------------------------|
| ma_sat_customer_address| hub_customer    | address_type  | address_line1, city, state_province, postal_code, country_code |

**Khi nào dùng:** 1 khách có nhiều địa chỉ (home, billing, shipping) cùng lúc.

### 5c. Effectivity Satellite (2 cái) — `automate_dv.eff_sat()`

Theo dõi **thời gian hiệu lực** của quan hệ trong Link (start_date / end_date). Auto end-dating = true.

| Satellite                  | Cha (Link)              | Driving FK   | Secondary FK  | Ý nghĩa                      |
|----------------------------|-------------------------|--------------|---------------|-------------------------------|
| eff_sat_customer_territory | link_customer_territory | customer_hk  | territory_hk  | Khách đổi vùng → đóng quan hệ cũ, mở mới |
| eff_sat_reseller_territory | link_reseller_territory | reseller_hk  | territory_hk  | Đại lý đổi vùng → tương tự    |

**Khi nào dùng:** quan hệ có hiệu lực theo thời gian (1 entity chỉ thuộc 1 phía tại 1 thời điểm).

### 5d. Status Tracking Satellite (1 cái) — viết tay SQL

Phát hiện entity **biến mất** khỏi extract (CRM xoá cứng = khách không còn trong file).

| Satellite                    | Cha           | Logic                                              |
|------------------------------|---------------|----------------------------------------------------|
| sat_customer_status_tracking | hub_customer  | So khách "đã biết" vs extract mới → 'I' (có mặt) / 'D' (biến mất). Chỉ ghi khi trạng thái đổi. |

### 5e. Reference Table (1 cái) — `automate_dv.ref_table()`

Dữ liệu tham chiếu, không cần Hub.

| Model        | Key         | Payload                                     |
|--------------|-------------|---------------------------------------------|
| ref_fx_rates | fx_rate_key | rate_date, base_currency, quote_currency, units_per_usd |

---

## 6. Business Vault

### as_of_dates
Tạo dãy ngày từ min đến max `load_datetime` của các hub chính (customer, order, product, reseller).

### PIT — Point-In-Time (2 cái)

Snapshot tại mỗi as_of_date: trỏ tới phiên bản satellite đang có hiệu lực.

| PIT            | Hub          | Satellite được ghép                                         |
|----------------|--------------|-------------------------------------------------------------|
| pit_customer   | hub_customer | sat_customer_profile, sat_customer_email, sat_customer_status |
| pit_product    | hub_product  | sat_product_erp                                             |

---

## 7. Sơ đồ quan hệ tổng thể

```
                              ┌─────────────┐
                              │ hub_territory│
                              └──────┬───────┘
                     ┌───────────────┼───────────────┐
                     │               │               │
              eff_sat_customer  eff_sat_reseller  sat_territory_erp
              _territory        _territory
                     │               │
         ┌───────────┴──┐    ┌───────┴──────┐
         │link_customer │    │link_reseller │
         │  _territory  │    │  _territory  │
         └───────┬──────┘    └───────┬──────┘
                 │                   │
          ┌──────┴──────┐     ┌──────┴──────┐
          │hub_customer │     │hub_reseller │
          └──────┬──────┘     └──────┬──────┘
                 │                   │
    ┌────────────┼────────────┐      │
    │            │            │      │
sat_customer  sat_customer  sat_customer   sat_reseller
 _profile      _status      _email
    │
    │  ma_sat_customer_address
    │
    │  sat_customer_status_tracking
    │
    ├─── link_account_customer ─── hub_web_account
    │                                   │
    │                             sat_web_account_shop
    │
    │         ┌──────────────┐
    │         │  hub_order   │
    │         └──────┬───────┘
    │                │
    │     ┌──────────┼──────────────┐
    │     │          │              │
    │  link_order  link_order    link_order
    │  _account    _line         _reseller
    │     │          │              │
    │     │    ┌─────┴─────┐        │
    │     │    │           │        │
    │   hub_  sat_order   sat_order hub_
    │   web_  _line_shop  _line_    reseller
    │   acct              reseller
    │          │
    │     hub_product ──── sal_product (SKU cũ → mới)
    │          │
    │     sat_product_erp
    │
    │     sat_order_shop
    │
    │     nh_link_shipment_event (payload: event_id, type, ts, warehouse, carrier)
    │
    └─── link_return_order_product ─── hub_return_ticket
              │                             │
         (order_hk, product_hk)       sat_return_ticket
```

---

## 8. Tóm tắt số lượng

| Loại                     | Số lượng |
|--------------------------|----------|
| Hub                      | 7        |
| Standard Link            | 7        |
| Non-Historized Link      | 1        |
| Same-As Link (SAL)       | 1        |
| Standard Satellite       | 11       |
| Multi-Active Satellite   | 1        |
| Effectivity Satellite    | 2        |
| Status Tracking Satellite| 1        |
| Reference Table          | 1        |
| PIT (Business Vault)     | 2        |
| **Tổng Raw Vault objects** | **32** |
