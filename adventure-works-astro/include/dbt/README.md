python3 -m scripts.check V1 V2 V3 
# aw_vault — Data Vault 2.0 trên 7 nguồn giả lập của AdventureWorks

Bản làm lại của `adventure_works` theo kiểu lab trong `career_path`: không còn SQL Server, không còn CDC qua Docker.
`scripts/simulate.py` đọc dữ liệu gốc trong `../data/*.csv`, dựng một "thế giới" AdventureWorks Cycles có 7 hệ thống
nguồn, rồi cho thời gian trôi qua **từng ngày**. Bạn dựng staging → raw vault → business vault → information mart
bằng dbt + automate_dv, và `scripts/check.py` chấm mart của bạn so với đáp án tính thẳng từ dữ liệu nguồn.

```
../data/*.csv ──► simulate.py ──► lab.duckdb (schema erp, crm, shop, reseller, wms, rma, ref)
                                     │                     │
                                     │                     └─► load_snowflake.py ──► Snowflake AWV_* (tuỳ chọn)
                                     ▼
                    dbt: staging → raw_vault → business_vault → marts ──► check.py (chấm target dev)
```

## Bắt đầu nhanh

Cần [uv](https://docs.astral.sh/uv/) (tự cài Python 3.13 theo `.python-version`).

```bash
cd aw_vault
uv sync && source .venv/bin/activate
export DBT_PROFILES_DIR=.
dbt deps

python scripts/simulate.py reset      # tạo lab.duckdb, nạp ngày 0 (lịch sử 01/01 → 30/11/2021)
python scripts/check.py               # lúc này mọi bài đều SKIP
```

Mỗi ngày làm việc:

```bash
python scripts/simulate.py next       # sang ngày kế tiếp
dbt build                             # vault của bạn nạp tiếp (incremental, insert-only)
python scripts/check.py               # chấm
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
- Model của bạn nằm trong cùng `lab.duckdb` (schema `dev_*`), `next` không đụng tới chúng. `reset`/`goto` xoá cả file.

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
| 7–12 | 07/12 → 12/12 | **6 sự cố production, bị giấu.** Hãy build, đọc lỗi/test, điều tra. Bí quá: `simulate.py status --reveal` |

Ngoài ra ngày nào cũng có đơn web mới, đơn đổi trạng thái, sự kiện kho, ticket trả hàng và vài thay đổi lặt vặt ở CRM.

## Gợi ý thiết kế vault

Đây chỉ là điểm xuất phát, bạn tự quyết định:

- **Hub**: customer, web_account, product, order, reseller, territory.
- **Link**: account–customer, order–account, order_line (order × product, `line_no` là dependent child),
  order–reseller, shipment_event–order, return–order–product, reseller–territory.
- **Satellite**: mỗi nguồn một satellite riêng (đừng gộp CRM và shop vào một sat). Multi-active satellite cho địa chỉ;
  effectivity satellite cho customer–territory và reseller–territory; status tracking cho khách bị xoá cứng.
- **Same-as link**: khi hai business key khác nhau là cùng một thực thể.
- **Business vault**: PIT cho dim, bridge cho fact, áp quy tắc nghiệp vụ (đơn huỷ, quy đổi tiền).

Quy ước mà `check.py` dựa vào để chấm raw vault: tên bảng bắt đầu bằng `hub_`, `link_`, `sat_`, `eff_sat_`, `ma_sat_`.
Cột hash key kết thúc bằng `_hk` hoặc `_pk`. Cột thời điểm nạp tên `load_datetime`, `load_ts` hoặc `ldts`. Cột hashdiff
chứa chữ `hashdiff`.

## Contract chấm bài

`check.py` tìm các bảng dưới đây trong bất kỳ schema nào của bạn (ưu tiên schema có chữ `mart`) trên target dev.
Tên cột phải đúng như sau; thêm cột khác thì thoải mái.

| Bài | Bảng | Grain | Cột bắt buộc |
|---|---|---|---|
| D1 | `dim_customer` | 1 dòng / `customer_code` từng có trong CRM | `customer_code`, `email` (lower + trim), `territory_code` (hiện tại), `is_deleted` |
| D2 | `dim_product` | 1 dòng / `product_key` | `product_key`, `product_sku` (hiện tại), `list_price`, `standard_cost`, `subcategory_name`, `category_name` |
| D3 | `dim_reseller` | 1 dòng / đại lý | `reseller_code`, `reseller_name`, `territory_code` (hiện tại) |
| F1 | `fct_order_lines` | 1 dòng / dòng đơn của **cả 2 kênh** | `order_number` (đại lý: `order_ref`), `line_no`, `channel` (`web`/`reseller`), `order_date`, `customer_code` (web; NULL nếu chưa xác định), `reseller_code` (reseller), `territory_code` (web: territory của đơn; reseller: territory của đại lý **tại ngày đặt**), `product_key`, `quantity`, `unit_price`, `currency_code`, `amount_local` = quantity × unit_price, `amount_usd` = round(amount_local / tỷ giá ngày đặt, 2), `is_cancelled` |
| F2 | `fct_daily_revenue` | ngày × kênh × territory | `order_date`, `channel`, `territory_code`, `order_count`, `quantity`, `revenue_usd` = tổng `amount_usd`, **bỏ đơn huỷ** |
| F3 | `fct_order_fulfillment` | 1 dòng / đơn có trong F1 | `order_number`, `channel`, `order_date`, `picked_at`, `shipped_at`, `delivered_at` (sự kiện đầu tiên mỗi loại) |
| F4 | `fct_returns` | 1 dòng / ticket | `ticket_id`, `order_number`, `product_key`, `quantity`, `status`, `refund_amount_usd` (chỉ khi `refunded`, quy đổi theo ngày hoàn) |

Thêm V1–V3 (tính toàn vẹn của raw vault) và P1–P6 (mỗi sự cố có bài chấm riêng, SKIP tới khi đến ngày đó).
`python scripts/check.py --list` in đủ danh sách.

## Chạy trên Snowflake

Target `dev` (DuckDB) dùng để làm bài và chấm. Muốn chạy cùng code trên Snowflake:

```bash
python scripts/load_snowflake.py --dry-run   # xem sẽ nạp gì
python scripts/load_snowflake.py             # ghi đè raw của ngày hiện tại lên <DB>.AWV_ERP, AWV_CRM, ...
dbt build --target snowflake

TARGET=snowflake ./scripts/replay.sh 12      # cả chuỗi ngày trên Snowflake (tốn credit mỗi lần chạy)
```

Cấu hình qua biến môi trường. Giá trị mặc định khớp profile cũ của `dbt_project/` (account, user `DBT`,
role `TRANSFORM`, `COMPUTE_WH`, database `ADVENTUREWORKS`, key `../rsa_key.p8`): `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`,
`SNOWFLAKE_ROLE`, `SNOWFLAKE_WAREHOUSE`, `SNOWFLAKE_DATABASE`, `SNOWFLAKE_PRIVATE_KEY_PATH`,
`SNOWFLAKE_PRIVATE_KEY_PASSPHRASE`, `AW_RAW_SCHEMA_PREFIX` (mặc định `AWV_`). Model trên Snowflake build vào
schema `AW_VAULT_*`. Role cần quyền tạo schema trong database đó.

`macros/automate_dv_duckdb.sql` là shim để automate_dv 0.11.5 chạy trên DuckDB. Trên Snowflake, automate_dv dùng
macro của chính nó.

## Cấu trúc

```
aw_vault/
├── scripts/
│   ├── simulate.py         ← sinh 7 nguồn theo ngày (reset / next / goto / status --reveal)
│   ├── check.py            ← chấm mart + raw vault, đáp án tính từ nguồn
│   ├── replay.sh           ← reset → từng ngày (build + runbook) → chấm
│   ├── load_snowflake.py   ← đẩy raw của ngày hiện tại lên Snowflake
│   └── hooks/              ← runbook after_day_<N>.sh của bạn (backfill, full-refresh...)
├── models/
│   ├── staging/_sources.yml
│   ├── raw_vault/  business_vault/  marts/
├── macros/automate_dv_duckdb.sql
├── dbt_project.yml  profiles.yml  packages.yml
└── pyproject.toml
```
