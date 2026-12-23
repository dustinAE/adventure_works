# aw_vault — Data Vault 2.0 trên 7 nguồn giả lập của AdventureWorks

Bản làm lại của `adventure_works` theo kiểu lab trong `career_path`: không còn SQL Server, không còn CDC qua Docker.
`scripts/simulate.py` đọc dữ liệu gốc trong `../data/*.csv`, dựng một "thế giới" AdventureWorks Cycles có 7 hệ thống
nguồn, rồi cho thời gian trôi qua **từng ngày**. Ta dựng staging → raw vault → business vault → information mart
bằng dbt + automate_dv, và `scripts/check.py` chấm mart so với đáp án tính thẳng từ dữ liệu nguồn.

```
../data/*.csv ──► simulate.py ──► lab.duckdb (schema erp, crm, shop, reseller, wms, rma, ref)
                                     │                     │
                                     │                     └─► load_snowflake.py ──► Snowflake AWV_* (tuỳ chọn)
                                     ▼
       dbt: staging → raw_vault → business_vault → information_marts ──► check.py (chấm target dev)
```

## Mục lục

- [Bắt đầu nhanh](#bắt-đầu-nhanh)
- [Thời gian trong lab](#thời-gian-trong-lab) · [7 nguồn](#7-nguồn) · [Kịch bản](#kịch-bản)
- [Kiến trúc dbt](#kiến-trúc-dbt)
- **Danh mục model**: [Staging](#1-staging--modelsstaging) · [Raw vault](#2-raw-vault--modelsraw_vault) ·
  [Business vault](#3-business-vault--modelsbusiness_vault) · [Information marts](#4-information-marts--modelsinformation_marts)
- [Test](#test) · [Contract chấm bài](#contract-chấm-bài) · [Chạy trên Snowflake](#chạy-trên-snowflake) · [Cấu trúc](#cấu-trúc)

## Bắt đầu nhanh

Cần [uv](https://docs.astral.sh/uv/) (tự cài Python 3.13 theo `.python-version`).

```bash
cd aw_vault
uv sync && source .venv/bin/activate
export DBT_PROFILES_DIR=.
export DBT_TARGET=dev                 # profiles.yml mặc định target snowflake
dbt deps

python scripts/simulate.py reset      # tạo lab.duckdb, nạp ngày 0 (lịch sử 01/01 → 30/11/2021)
python scripts/check.py               # lúc này mọi bài đều SKIP
```

Mỗi ngày làm việc:

```bash
python scripts/simulate.py next       # sang ngày kế tiếp
dbt build                             # vault nạp tiếp (incremental, insert-only)
python scripts/check.py               # chấm tất cả
python -m scripts.check V1 V2 V3      # hoặc chỉ chấm vài bài
python scripts/simulate.py status     # xem đã xảy ra những gì
```

Khi sửa model raw vault (đổi hash key, thêm satellite...), chạy lại cả chuỗi ngày để chắc vault vẫn đúng khi dữ liệu
thay đổi theo thời gian: `./scripts/replay.sh 6` hoặc `./scripts/replay.sh 12`.
`simulate.py goto N` nhảy thẳng tới ngày N nhưng vault sẽ không thấy các ngày ở giữa, nên chỉ dùng để xem dữ liệu.

## Thời gian trong lab

- Ngày N có ngày nghiệp vụ **30/11/2021 + N** (ngày 1 = thứ Tư 01/12, ngày 12 = Chủ Nhật 12/12).
- Connector nạp dữ liệu của ngày nghiệp vụ d lúc **06:00 sáng d+1**. Cột `_loaded_at` của mọi bảng là thời điểm này.
- `simulate.py` ghi lại toàn bộ bảng nguồn mỗi ngày nhưng giữ đúng ngữ nghĩa của từng nguồn: bảng append-only không
  mất dòng; bảng ghi đè chỉ đổi những dòng thật sự thay đổi, và dòng đổi luôn mang `_loaded_at` mới.
- Model nằm trong cùng `lab.duckdb` (schema `dev_*`), `next` không đụng tới chúng. `reset`/`goto` xoá cả file.

## 7 nguồn

| Schema | Hệ thống | Kiểu nạp | Business key | Ghi chú cho Data Vault |
|---|---|---|---|---|
| `erp` | ERP sản xuất (AdventureWorks gốc) | Trạng thái hiện tại, ghi đè | `product_key`, `product_sku`, `territory_code` | SKU là mã dùng chung với các nguồn khác, nhưng không bất biến |
| `crm` | CRM khách hàng | **Extract đầy đủ mỗi ngày, append** | `customer_code` (AW000xxxxx) | Phát hiện xoá cứng bằng extract; `customer_addresses` nhiều dòng / khách → multi-active satellite; `territory_code` → effectivity |
| `shop` | Web store OLTP | `accounts`, `orders` ghi đè; `order_lines` append | `web_account_id`, `order_number` | Đơn chỉ biết tài khoản web, không biết khách CRM. `crm_customer_code` được điền trễ 1 ngày |
| `reseller` | Cổng đại lý B2B | File tuần (thứ Hai), append | `reseller_code`, `order_ref` | Dữ liệu về trễ tới 7 ngày; territory của đại lý có ngày hiệu lực |
| `wms` | Kho / vận chuyển | Log sự kiện, append, at-least-once | `event_id`, `order_ref` | Một `order_ref` trỏ tới đơn của 2 nguồn khác nhau; sự kiện có thể tới trước đơn |
| `rma` | CSKH / trả hàng | Ghi đè trạng thái | `ticket_id` | Ticket trỏ tới đơn web + SKU |
| `ref` | Tỷ giá, lịch | Append | `rate_date` + `quote_currency` | Chỉ có ngày làm việc → reference table |

Chi tiết từng bảng: `models/staging/_sources.yml`. Tiền của shop và reseller theo **tiền địa phương** của territory
(USD, CAD, EUR, GBP, AUD). Quy đổi USD bằng `ref.fx_rates` của ngày làm việc gần nhất ≤ ngày cần quy đổi.

## Kịch bản

| Ngày | Nghiệp vụ | Chuyện xảy ra |
|---|---|---|
| 0 | 30/11 | Nạp ban đầu: lịch sử 01/01 → 30/11/2021 của cả 7 nguồn |
| 1 | T4 01/12 | ERP giảm giá niêm yết 10% cho 3 mẫu xe bán chạy. CRM cập nhật vài thuộc tính khách |
| 2 | T5 02/12 | CRM: 3 khách thêm địa chỉ shipping, 2 khách đổi email. WMS có sự kiện về trễ |
| 3 | T6 03/12 | ERP ra sản phẩm mới. 1 khách chuyển từ Pháp sang Đức (territory + địa chỉ) |
| 4 | T7 04/12 | Không có tỷ giá. 1 khách yêu cầu xoá dữ liệu (GDPR): CRM xoá cứng, shop đóng tài khoản, xoá email |
| 5 | CN 05/12 | Không có tỷ giá. ERP tăng giá vốn 6% cho 8 phụ kiện |
| 6 | T2 06/12 | File đại lý tuần 29/11 → 05/12 về. 1 đại lý mới, 1 đại lý chuyển territory (hiệu lực 01/12) |
| 7–12 | 07/12 → 12/12 | **6 sự cố production, bị giấu.** Build, đọc lỗi/test, điều tra. Bí quá: `simulate.py status --reveal` |

Ngoài ra ngày nào cũng có đơn web mới, đơn đổi trạng thái, sự kiện kho, ticket trả hàng và vài thay đổi lặt vặt ở CRM.

Sự cố đã xử lý:

| Sự cố | Ngày | Triệu chứng | Cách xử lý |
|---|---|---|---|
| P1 | 7 | Connector ghi một batch 2 lần → `shop.orders` / `shop.order_lines` có dòng trùng y hệt | `SELECT DISTINCT` trong `stg_shop__orders`, `stg_shop__order_lines` |
| P2 | 8 | CRM đổi tên cột `email` → `email_address` | `stg_crm__customers` dò cột trong nguồn (`adapter.get_columns_in_relation`), giữ tên chuẩn `email` |
| P3 | 9 | Shop gộp tài khoản alias, thêm cột `merged_into_account_id` | `stg_shop__accounts` đọc cột mới → `sal_web_account` → `bsat_order_party` quy đơn alias về khách của tài khoản chính. Chi tiết: `note.md` |
| P4 | 10 | ERP đổi mã SKU (`erp.sku_changes`) | `sal_product` → `bv_product_same_as` (map mọi `product_hk` về master) → `bv_sat_product_resolved`, `fct_returns.master_product_hk` |

P5 (ngày 11–12, restate đơn GB) và P6 (ngày 12, WMS gửi lại sự kiện / file đại lý v2) chưa xử lý.

## Kiến trúc dbt

| Layer | Thư mục | Materialization | Schema (dev) | Vai trò |
|---|---|---|---|---|
| Staging | `models/staging` | view | `dev_staging` | Hard rule: đổi tên, trim, lower/upper, ép kiểu. 1 model / bảng nguồn |
| Hashed stage | `models/raw_vault/stage` | view | `dev_raw_vault` | `automate_dv.stage`: thêm hash key, hashdiff, `load_datetime`, `record_source` |
| Raw vault | `models/raw_vault/{hub,link,sat,ref}` | incremental, insert-only | `dev_raw_vault` | Hub, link, sat, ma_sat, eff_sat, status tracking, ref table |
| Business vault | `models/business_vault` | table | `dev_business_vault` | PIT, bridge, business satellite, soft rule (tỷ giá) |
| Information marts | `models/information_marts` | table | `dev_information_marts` | Star schema (dim/fct) cho check.py, semantic layer MetricFlow |

Quy ước đặt tên:

- Hash key: `<entity>_hk`, link: `link_<a>_<b>_hk`. Hashdiff: `<sat>_hashdiff`. Thuật toán: MD5 (`vars.hash`).
- Mọi bảng vault có `load_datetime` (= `_loaded_at` của nguồn) và `record_source` (vd. `CRM.CUSTOMERS`).
- Sat thường bật `apply_source_filter: true` (trong `dbt_project.yml`): chỉ nạp dòng có `load_datetime` mới hơn bản mới
  nhất đã lưu, vì CRM/nguồn append chứa lại cả các ngày cũ.
- Ghost record trong PIT: hash `'0' × 32`, ldts `1900-01-01`.

Luồng chính tới F1 (`fct_order_lines`):

```
stg_shop__orders ─┐                                                    ┌─ bsat_order_party ──────┐
stg_shop__order_lines ─► *_hashed ─► hub_order, link_order_line,   ──► bridge_order_line ─┼─ bsat_order_territory ──┼─► fct_order_lines ─► fct_daily_revenue
stg_reseller__order_lines ─┘          sat_order_line_shop/_reseller,                      ├─ bsat_order_status ─────┤
                                      sat_order_shop, eff_sat_reseller_territory          └─ bsat_order_line_amount ┘
                                                                          ref_fx_rates ─► bv_fx_rate_range ─┘
```

---

## Danh mục model

### 1. Staging — `models/staging`

Hard rule, không đổi nghĩa dữ liệu. Mô tả cột + test: `_staging__models.yml`. Nguồn: `_sources.yml`.

| Model | Nguồn | Grain | Ghi chú |
|---|---|---|---|
| `stg_crm__customers` | `crm.customers` | khách × extract | Trim, `email` lower + trim. **Có watermark**: chỉ lấy `_loaded_at > max(load_datetime)` của `sat_customer_status` (đọc qua `adapter.get_relation` để tránh vòng DAG). Lần đầu hoặc `--full-refresh` lấy toàn bộ |
| `stg_crm__customer_addresses` | `crm.customer_addresses` | khách × loại địa chỉ × extract | `address_type` lower, `country_code` upper |
| `stg_erp__products` | `erp.products` | 1 / `product_key` | Trim các cột text |
| `stg_erp__product_subcategories` | `erp.product_subcategories` | 1 / subcategory | |
| `stg_erp__product_categories` | `erp.product_categories` | 1 / category | |
| `stg_erp__sku_changes` | `erp.sku_changes` | 1 / lần đổi SKU | `old_sku` → `new_sku`, `effective_date` |
| `stg_erp__territories` | `erp.territories` | 1 / territory | `currency_code` upper |
| `stg_ref__fx_rates` | `ref.fx_rates` | ngày × cặp tiền | Chỉ ngày làm việc |
| `stg_ref__calendar` | `ref.calendar` | 1 / ngày | |
| `stg_shop__accounts` | `shop.accounts` | 1 / tài khoản web | `email` lower; `crm_customer_code` có thể NULL (CRM đồng bộ trễ) |
| `stg_shop__orders` | `shop.orders` | 1 / đơn | `SELECT DISTINCT` chống batch nạp 2 lần (P1) |
| `stg_shop__order_lines` | `shop.order_lines` | đơn × line_no × lần nạp | `sku` → `product_sku`; `SELECT DISTINCT` (P1) |
| `stg_reseller__resellers` | `reseller.resellers` | 1 / đại lý | Có `territory_effective_from` |
| `stg_reseller__order_lines` | `reseller.order_lines` | đơn × line_no | `sku` → `product_sku`, có `discount_pct`, `_file_name` |
| `stg_wms__shipment_events` | `wms.shipment_events` | 1 / sự kiện (có thể trùng) | |
| `stg_rma__return_tickets` | `rma.return_tickets` | 1 / ticket | `sku` → `product_sku`; `currency_code` NULL → `'N/A'` |

### 2. Raw vault — `models/raw_vault`

Insert-only, incremental. Mô tả + test: `_raw_vault.yml`.

#### 2.1 Hashed stage — `stage/`

Mỗi model gọi `automate_dv.stage` trên một model staging. `load_datetime = _loaded_at`.

| Model | Từ | Hash key / hashdiff sinh ra | Cột derive thêm |
|---|---|---|---|
| `stg_crm__customers_hashed` | `stg_crm__customers` | `customer_hk`, `territory_hk`, `link_customer_territory_hk`, hashdiff profile / status / email | `effective_from`, `start_date` = `_extract_date`, `end_date` = 9999-12-31 |
| `stg_crm__customers_hashed_latest` | `stg_crm__customers_hashed` | (giữ nguyên) | Chỉ giữ extract **mới nhất**. Cần cho `eff_sat_customer_territory`: nếu staging còn extract cũ, quan hệ cũ không bao giờ bị đóng |
| `stg_crm__customer_addresses_hashed` | `stg_crm__customer_addresses` | `customer_hk`, `customer_address_hashdiff` | `effective_from` |
| `stg_crm__customer_addresses_hashed_latest` | `stg_crm__customer_addresses_hashed` | (giữ nguyên) | Chỉ extract mới nhất. `ma_sat` so cả nhóm địa chỉ, không có `apply_source_filter` |
| `stg_erp__products_hashed` | `stg_erp__products` | `product_hk` (theo **SKU**), `product_erp_hashdiff` | |
| `stg_erp__sku_changes_hashed` | `stg_erp__sku_changes` | `product_hk` (SKU cũ), `new_product_hk` (SKU mới), `sal_product_hk` | `effective_from` |
| `stg_erp__territories_hashed` | `stg_erp__territories` | `territory_hk`, `territory_hashdiff` | |
| `stg_ref__fx_rates_hashed` | `stg_ref__fx_rates` | không hash | `fx_rate_key = quote_currency \| rate_date` |
| `stg_shop__accounts_hashed` | `stg_shop__accounts` | `web_account_hk`, `customer_hk` (từ `crm_customer_code`, NULL thì hub bỏ qua), `link_account_customer_hk`, `web_account_hashdiff` | `customer_code` alias |
| `stg_shop__orders_hashed` | `stg_shop__orders` | `order_hk`, `web_account_hk`, `link_order_account_hk`, `order_shop_hashdiff` | |
| `stg_shop__order_lines_hashed` | `stg_shop__order_lines` | `order_hk`, `product_hk`, `link_order_line_hk` (order + sku + line_no), `order_line_shop_hashdiff` | |
| `stg_reseller__resellers_hashed` | `stg_reseller__resellers` | `reseller_hk`, `territory_hk`, `link_reseller_territory_hk`, `reseller_hashdiff` | `start_date` = `territory_effective_from` (có thể lùi về quá khứ) |
| `stg_reseller__order_lines_hashed` | `stg_reseller__order_lines` | `order_hk`, `reseller_hk`, `product_hk`, `link_order_reseller_hk`, `link_order_line_hk`, `order_line_reseller_hashdiff` | `order_number` = `order_ref` |
| `stg_wms__shipment_events_hashed` | `stg_wms__shipment_events` | `order_hk`, `link_shipment_event_hk` (event_id + order_ref) | `order_number` = `order_ref` |
| `stg_rma__return_tickets_hashed` | `stg_rma__return_tickets` | `return_ticket_hk`, `order_hk`, `product_hk`, `link_return_order_product_hk`, `return_ticket_hashdiff` (không gồm `updated_at`) | |

#### 2.2 Hub — `hub/`

| Model | Business key | Nạp từ |
|---|---|---|
| `hub_customer` | `customer_code` | CRM customers, shop accounts (`crm_customer_code`) |
| `hub_web_account` | `web_account_id` | shop accounts, shop orders |
| `hub_product` | `product_sku` | ERP products, shop + reseller order lines, RMA tickets |
| `hub_order` | `order_number` (reseller: `order_ref`) | shop orders + lines, reseller lines, WMS events, RMA tickets. Đơn web và đơn đại lý dùng chung hub |
| `hub_reseller` | `reseller_code` | reseller resellers + order lines |
| `hub_territory` | `territory_code` | ERP territories, CRM customers, resellers |
| `hub_return_ticket` | `ticket_id` | RMA tickets |

#### 2.3 Link — `link/`

| Model | Loại | Nối | Ghi chú |
|---|---|---|---|
| `link_account_customer` | link | web_account ↔ customer | Chỉ có khi shop đã điền `crm_customer_code` |
| `link_customer_territory` | link | customer ↔ territory | Lịch sử hiệu lực nằm ở `eff_sat_customer_territory` |
| `link_order_account` | link | order ↔ web_account | Chỉ đơn web |
| `link_order_line` | link + dependent child | order ↔ product, `line_no` | `line_no` nằm trong hash và giữ thành cột. Dùng chung cho cả 2 kênh |
| `link_order_reseller` | link | order ↔ reseller | Chỉ đơn đại lý |
| `link_reseller_territory` | link | reseller ↔ territory | Lịch sử ở `eff_sat_reseller_territory` |
| `link_return_order_product` | link | return_ticket ↔ order ↔ product | |
| `nh_link_shipment_event` | non-historized link | event ↔ order | Sự kiện kho không bao giờ đổi → payload (`event_id`, `event_type`, `event_ts`, `warehouse_code`, `carrier`) nằm ngay trong link |
| `sal_product` | same-as link | product (SKU cũ) ↔ product (SKU mới) | Cùng một sản phẩm đổi SKU (P4) |
| `sal_web_account` | same-as link | web_account (alias) ↔ web_account (chính) | Từ `merged_into_account_id` của `shop.accounts` (P3) |

#### 2.4 Satellite — `sat/`

| Model | Loại | Parent | Payload | Nguồn |
|---|---|---|---|---|
| `sat_customer_profile` | sat | `customer_hk` | title, first/last name, birth_date, gender | CRM |
| `sat_customer_email` | sat | `customer_hk` | email | CRM (tách riêng vì email đổi nhiều + GDPR) |
| `sat_customer_status` | sat | `customer_hk` | marital_status, annual_income, children, education, occupation, home_owner | CRM. Cũng là mốc watermark cho `stg_crm__customers` |
| `sat_customer_status_tracking` | status tracking (viết tay) | `customer_hk` | `status` = `I` (có mặt) / `D` (biến mất khỏi extract) | CRM. Chỉ ghi khi trạng thái đổi. Nhớ "khách đã từng thấy" từ chính bảng này, vì staging có watermark |
| `ma_sat_customer_address` | multi-active sat | `customer_hk`, CDK `address_type` | address_line1, city, state_province, postal_code, country_code | CRM addresses (bản latest). Mỗi `load_datetime` là một nhóm địa chỉ hoàn chỉnh |
| `eff_sat_customer_territory` | effectivity sat | `link_customer_territory_hk`, driving key = customer | start_date / end_date | CRM (bản latest), auto end-dating |
| `eff_sat_reseller_territory` | effectivity sat | `link_reseller_territory_hk`, driving key = reseller | start_date = `territory_effective_from` | Resellers. Cho phép tra territory **tại ngày đặt** |
| `sat_web_account_shop` | sat | `web_account_hk` | email, display_name, crm_customer_code, account_status | shop |
| `sat_order_shop` | sat | `order_hk` | sales_territory_key, currency_code, order_ts, payment_method, status | shop orders |
| `sat_order_line_shop` | sat | `link_order_line_hk` | quantity, unit_price | shop |
| `sat_order_line_reseller` | sat | `link_order_line_hk` | order_date, quantity, unit_price, discount_pct, currency_code | reseller |
| `sat_product_erp` | sat | `product_hk` | product_key, name, model, description, color, size, style, subcategory_key, standard_cost, list_price | ERP |
| `sat_territory_erp` | sat | `territory_hk` | sales_territory_key, region, country, continent, currency_code | ERP |
| `sat_reseller` | sat | `reseller_hk` | reseller_name, business_type, joined_date | reseller |
| `sat_return_ticket` | sat | `return_ticket_hk` | quantity, reason, status, refund_amount, currency_code, created_at, updated_at | RMA. `updated_at` không nằm trong hashdiff nhưng được lưu (F4 cần ngày hoàn) |

#### 2.5 Reference — `ref/`

| Model | Khoá | Ghi chú |
|---|---|---|
| `ref_fx_rates` | `fx_rate_key` (khoá tự nhiên, không hash) | Tỷ giá USD → CAD/EUR/GBP/AUD, chỉ ngày làm việc. Quy tắc "ngày gần nhất ≤ ngày cần" để ở business vault |

### 3. Business vault — `models/business_vault`

Materialized `table`, build lại toàn bộ mỗi lần. Mô tả + test: `_business_vault.yml`.

#### 3.1 Khung thời gian + PIT — `as_of_dates.sql`, `pit/`

| Model | Grain | Ghi chú |
|---|---|---|
| `as_of_dates` | 1 / ngày | Date spine từ `load_datetime` nhỏ nhất → lớn nhất của các hub customer/order/product/reseller |
| `pit_customer` | customer × as_of_date | `automate_dv.pit` → `sat_customer_profile`, `sat_customer_email`, `sat_customer_status` |
| `pit_order` | order × as_of_date | → `sat_order_shop` |
| `pit_reseller` | reseller × as_of_date | → `sat_reseller` |
| `pit_product` | product × as_of_date | **SQL viết tay** → `sat_product_erp`. Chỉ ghép product với ngày từ khi có trong hub (không sinh ghost vô nghĩa) |

#### 3.2 Bridge — `bridge/`

| Model | Grain | Ghi chú |
|---|---|---|
| `bridge_order_line` | 1 / order line (cả 2 kênh) | **Khung chính cho F1/F3.** Union shop + reseller, lấy bản sat mới nhất của mỗi dòng. Đơn web lấy `order_date`, `currency_code` từ header `sat_order_shop` mới nhất (không ràng buộc ldts header ≤ ldts dòng vì header thường nạp sau). `discount_pct` = 0 cho web. `line_amount` = qty × price × (1 − discount) |
| `bridge_customer_order` | customer × order | customer → web_account → order |
| `bridge_order_shipment` | 1 / shipment event | order → `nh_link_shipment_event` |
| `bridge_return_order_product` | 1 / ticket | ticket → order + product + trạng thái mới nhất của `sat_return_ticket` |

#### 3.3 Business satellite — `bsat/`

Phục vụ F1 (mỗi cột của F1 lấy từ đúng một bsat):

| Model | Grain | Quy tắc nghiệp vụ |
|---|---|---|
| `bsat_order_party` | 1 / order | Web: `customer_code` từ bản mới nhất của `sat_web_account_shop` (`''` → NULL). Reseller: `reseller_code` |
| `bsat_order_territory` | 1 / order | Web: `sales_territory_key` của đơn → `territory_code` qua `sat_territory_erp`. Reseller: territory của đại lý **tại ngày đặt** theo `eff_sat_reseller_territory`; khoảng đầu tiên mở từ 1900-01-01 |
| `bsat_order_status` | 1 / đơn web | Status mới nhất, `is_cancelled = status = 'cancelled'` |
| `bsat_order_line_amount` | 1 / order line | `amount_local` = qty × unit_price (không trừ discount, theo spec F1). `amount_usd` = round(amount_local / tỷ giá ngày đặt, 2), tỷ giá từ `bv_fx_rate_range` |

Phục vụ dim / semantic layer:

| Model | Grain | Quy tắc nghiệp vụ |
|---|---|---|
| `bv_sat_customer_current_territory` | 1 / customer | Territory đang mở (`end_date` = 9999-12-31) + thuộc tính territory |
| `bv_product_same_as` | 1 / product_hk trong hub | Map `original_product_hk` → `product_hk` master (SKU mới nhất) qua `sal_product` |
| `bv_sat_product_resolved` | 1 / product | Bản mới nhất của `sat_product_erp`, resolve SKU qua `sal_product` (SKU cũ → SKU mới), thêm `subcategory_name`, `category_name`. Giữ `original_product_hk` để join ngược từ dòng đơn |
| `bv_sat_order_line_amount` | 1 / order line | gross / discount / net amount + `net_amount_usd`, tỷ giá từ `bv_fx_rate_daily` (inner join). Nguồn của `fct_sales` |
| `bsat_order_line_usd` | 1 / order line | Bản cũ của `bv_sat_order_line_amount` (`line_amount_usd`). Hiện không model nào dùng |
| `bv_order_line` | — | **Nháp, chưa xong**: các CTE chưa được dùng, chỉ `select *` từ `bridge_order_line` |

#### 3.4 Soft rule — `soft_rule/`

| Model | Grain | Quy tắc |
|---|---|---|
| `bv_fx_rate_range` | currency × khoảng `[valid_from, valid_to)` | Mỗi ngày có tỷ giá mở một khoảng tới ngày có tỷ giá kế tiếp; khoảng cuối mở tới 9999-12-31; thêm dòng `USD = 1`. Dùng cho F1 và F4 |
| `bv_fx_rate_daily` | ngày × cặp tiền | Gap-fill cuối tuần / ngày nghỉ bằng tỷ giá gần nhất trước đó, trong khoảng min → max `rate_date`. Không có USD, không phủ ngày sau tỷ giá cuối |

### 4. Information marts — `models/information_marts`

Mô tả + test: `_information_marts.yml`. Semantic model: `_semantic_models.yml`. Metric: `_metrics.yml`.

#### 4.1 Bài chấm (check.py)

| Bài | Model | Grain | Xây từ |
|---|---|---|---|
| D1 | `dim_customer` | 1 / customer từng có trong CRM | `pit_customer` (as_of_date mới nhất) → profile, email, status; `bv_sat_customer_current_territory`; địa chỉ `home` mới nhất từ `ma_sat_customer_address`; `is_deleted` = trạng thái mới nhất trong `sat_customer_status_tracking` là `D` |
| D2 | `dim_product` | 1 / product | `hub_product` ⨝ `bv_sat_product_resolved` |
| D3 | `dim_reseller` | 1 / reseller | `hub_reseller` + bản mới nhất `sat_reseller` + territory đang mở trong `eff_sat_reseller_territory` + `dim_territory` |
| F1 | `fct_order_lines` | 1 / dòng đơn, cả 2 kênh | `bridge_order_line` + `hub_order` + `bsat_order_party` / `_territory` / `_status` / `_line_amount` + `bv_sat_product_resolved` (lấy `product_key`). Đơn reseller không có status → `is_cancelled = false` |
| F2 | `fct_daily_revenue` | ngày × kênh × territory | Cộng gộp từ F1, bỏ đơn huỷ → F1 và F2 luôn khớp |
| F3 | `fct_order_fulfillment` | 1 / đơn có trong F1 | Đơn từ `bridge_order_line` + sự kiện đầu tiên mỗi loại (`picked`, `shipped`, `delivered`) từ `bridge_order_shipment`, đã distinct theo `event_id` (WMS at-least-once) |
| F4 | `fct_returns` | 1 / ticket | `bridge_return_order_product`. `refund_amount_usd` chỉ khi `refunded`, quy đổi theo tỷ giá **ngày hoàn** (`updated_at`), không theo `load_datetime` |

#### 4.2 Model bổ sung (semantic layer / BI)

| Model | Grain | Ghi chú |
|---|---|---|
| `dim_territory` | 1 / territory | `hub_territory` + bản mới nhất `sat_territory_erp` |
| `dim_calendar` | 1 / ngày | Từ `stg_ref__calendar`: year, month, day, quarter, day_of_week, day_name, is_weekend |
| `fct_sales` | 1 / order line | Từ `bv_sat_order_line_amount`: gross / discount / net, `net_amount_usd`, `reseller_hk`. Khác F1: tính **sau discount** và bỏ dòng không có tỷ giá ngày |
| `fct_shipments` | 1 / shipment event | Từ `bridge_order_shipment` + `order_number`, `event_date` |
| `metricflow_time_spine` | 1 / ngày, 2000 → 2030 | `dbt_utils.date_spine`, bắt buộc cho MetricFlow |

#### 4.3 Semantic layer

Semantic model trên `dim_customer`, `dim_product`, `dim_territory`, `dim_reseller`, `dim_calendar`, `fct_sales`,
`fct_returns`, `fct_shipments`. Metric trong `_metrics.yml`:

- Simple: `revenue`, `total_quantity`, `total_gross_amount`, `total_discount_amount`, `total_net_amount`,
  `order_line_count`, `avg_discount_pct`, `return_quantity`, `total_refund_amount`, `total_refund_amount_usd`,
  `return_ticket_count`, `shipment_event_count`
- Ratio: `average_order_value`, `discount_rate`, `avg_refund_per_return`
- Cumulative: `cumulative_revenue`, `mtd_revenue`

## Test

- Generic test (unique, not_null, relationships, accepted_values...) trong các file `_*.yml` của từng layer.
- Singular test trong `tests/`:

| Test | Kiểm tra |
|---|---|
| `assert_bridge_order_line_no_dual_channel` | Một order line không được xuất hiện ở cả 2 kênh |
| `assert_fct_sales_net_amount_non_negative` | `net_amount`, `net_amount_usd` của `fct_sales` không âm |
| `assert_fx_no_nulls_after_gap_fill` | `bv_fx_rate_daily` không còn NULL sau gap-fill |
| `assert_pit_no_future_satellite_version` | PIT không trỏ tới phiên bản sat có ldts > as_of_date |
| `assert_sat_loaded_after_hub` | Sat không có `load_datetime` sớm hơn hub cha |
| `warn_duplicate_web_accounts` (warn) | Nhiều tài khoản web cùng email chuẩn hoá (bỏ `+alias`) |
| `warn_orphan_accounts_match_crm` (warn) | Tài khoản chưa có mã CRM nhưng email khớp một khách CRM |

## Contract chấm bài

`check.py` tìm các bảng dưới đây trong bất kỳ schema nào (ưu tiên schema có chữ `mart`) trên target dev.
Tên cột phải đúng như sau; thêm cột khác thì thoải mái.

| Bài | Bảng | Grain | Cột bắt buộc |
|---|---|---|---|
| D1 | `dim_customer` | 1 dòng / `customer_code` từng có trong CRM | `customer_code`, `email` (lower + trim), `territory_code` (hiện tại), `is_deleted` |
| D2 | `dim_product` | 1 dòng / `product_key` | `product_key`, `product_sku` (hiện tại), `list_price`, `standard_cost`, `subcategory_name`, `category_name` |
| D3 | `dim_reseller` | 1 dòng / đại lý | `reseller_code`, `reseller_name`, `territory_code` (hiện tại) |
| F1 | `fct_order_lines` | 1 dòng / dòng đơn của **cả 2 kênh** | `order_number` (đại lý: `order_ref`), `line_no`, `channel` (`web`/`reseller`), `order_date`, `customer_code` (web; NULL nếu chưa xác định), `reseller_code` (reseller), `territory_code` (web: territory của đơn; reseller: territory của đại lý **tại ngày đặt**), `product_key`, `quantity`, `unit_price`, `currency_code`, `amount_local` = quantity × unit_price, `amount_usd` = round(amount_local / tỷ giá ngày đặt, 2), `is_cancelled` |
| F2 | `fct_daily_revenue` | ngày × kênh × territory | `order_date`, `channel`, `territory_code`, `order_count`, `quantity`, `revenue_usd` = tổng `amount_usd`, **bỏ đơn huỷ** |
| F3 | `fct_order_fulfillment` | 1 dòng / đơn có trong F1 | `order_number`, `channel`, `order_date`, `picked_at`, `shipped_at`, `delivered_at` (sự kiện đầu tiên mỗi loại) |
| F4 | `fct_returns` | 1 dòng / ticket | `ticket_id`, `order_hk`, `product_hk` (MD5 của `order_number` / SKU trên ticket), `quantity`, `status`, `refund_amount_usd` (chỉ khi `refunded`, quy đổi theo ngày hoàn) |

Thêm V1–V3 (tính toàn vẹn của raw vault) và P1–P6 (mỗi sự cố có bài chấm riêng, SKIP tới khi đến ngày đó).
`python scripts/check.py --list` in đủ danh sách.

Quy ước mà `check.py` dựa vào để chấm raw vault: tên bảng bắt đầu bằng `hub_`, `link_`, `sat_`, `eff_sat_`, `ma_sat_`.
Cột hash key kết thúc bằng `_hk` hoặc `_pk`. Cột thời điểm nạp tên `load_datetime`, `load_ts` hoặc `ldts`. Cột hashdiff
chứa chữ `hashdiff`.

## Chạy trên Snowflake

Target `dev` (DuckDB) dùng để làm bài và chấm. Muốn chạy cùng code trên Snowflake:

```bash
python scripts/load_snowflake.py --dry-run   # xem sẽ nạp gì
python scripts/load_snowflake.py             # ghi đè raw của ngày hiện tại lên <DB>.AWV_ERP, AWV_CRM, ...
dbt build --target snowflake

TARGET=snowflake ./scripts/replay.sh 12      # cả chuỗi ngày trên Snowflake (tốn credit mỗi lần chạy)
```

Trước lần đầu, chạy `scripts/snowflake_setup.sql` bằng `ACCOUNTADMIN`: tạo database `ADVENTUREWORKS`, 3 warehouse
XSMALL và 3 user quyền tối thiểu: `INGEST`/`LOADER`/`LOAD_WH` (nạp raw `AWV_*`), `DBT`/`TRANSFORM`/`COMPUTE_WH`
(build `AW_VAULT_*`), `VISUALIZE`/`REPORTER`/`REPORT_WH` (BI, chỉ đọc `AW_VAULT_INFORMATION_MARTS`).

Cấu hình qua biến môi trường: `DBT_TARGET` (mặc định `snowflake`), `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_DATABASE`,
`SNOWFLAKE_USER` / `_ROLE` / `_WAREHOUSE` (dbt, mặc định `DBT` / `TRANSFORM` / `COMPUTE_WH`),
`SNOWFLAKE_LOADER_USER` / `_ROLE` / `_WAREHOUSE` (loader, mặc định `INGEST` / `LOADER` / `LOAD_WH`),
`SNOWFLAKE_PRIVATE_KEY_PATH` (mặc định `secrets/rsa_key.p8`), `SNOWFLAKE_PRIVATE_KEY_PASSPHRASE`,
`AW_RAW_SCHEMA_PREFIX` (mặc định `AWV_`). Model trên Snowflake build vào schema `AW_VAULT_*`.

`macros/automate_dv_duckdb.sql` là shim để automate_dv 0.11.5 chạy trên DuckDB. Trên Snowflake, automate_dv dùng
macro của chính nó. Các model business vault dùng macro cross-database (`dbt_utils.date_spine`,
`dbt_utils.generate_series`, `dbt.dateadd`) nên chạy được trên cả 2 target.

## Cấu trúc

```
aw_vault/
├── scripts/
│   ├── simulate.py         ← sinh 7 nguồn theo ngày (reset / next / goto / status --reveal)
│   ├── check.py            ← chấm mart + raw vault, đáp án tính từ nguồn
│   ├── replay.sh           ← reset → từng ngày (build + runbook) → chấm
│   ├── load_snowflake.py   ← đẩy raw của ngày hiện tại lên Snowflake
│   ├── snowflake_setup.sql ← tạo database / warehouse / role / user trên Snowflake
│   └── hooks/              ← runbook after_day_<N>.sh (backfill, full-refresh...)
├── models/
│   ├── staging/            ← _sources.yml, _staging__models.yml, stg_<nguồn>__<bảng>.sql
│   ├── raw_vault/
│   │   ├── stage/          ← *_hashed (automate_dv.stage), *_latest
│   │   ├── hub/  link/  sat/  ref/
│   │   └── _raw_vault.yml
│   ├── business_vault/
│   │   ├── as_of_dates.sql
│   │   ├── pit/  bridge/  bsat/  soft_rule/
│   │   └── _business_vault.yml
│   └── information_marts/  ← dim_*, fct_*, _metrics.yml, _semantic_models.yml
├── tests/                  ← singular test assert_*.sql (error), warn_*.sql (cảnh báo)
├── dags/dbt_aw_vault.py    ← 2 DAG Airflow (Cosmos): aw_vault_duckdb, aw_vault_snowflake
├── macros/automate_dv_duckdb.sql
├── dbt_project.yml  profiles.yml  packages.yml
└── pyproject.toml
```
