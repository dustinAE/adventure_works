# Adventure Works — Data Vault 2.0 Lab

Dự án thực hành dựng **Data Vault 2.0** từ đầu tới cuối trên dữ liệu AdventureWorks Cycles: giả lập 7 hệ thống
nguồn thay đổi **theo từng ngày**, xây vault bằng **dbt + automate_dv**, chạy được trên **DuckDB** (local) lẫn
**Snowflake**, điều phối bằng **Airflow (Astro + Cosmos)** và trực quan hoá bằng **Power BI**.

> Tài liệu chi tiết từng model, contract chấm bài và kịch bản ngày nằm ở [aw_vault/README.md](aw_vault/README.md).
> Ghi chú xử lý schema change và sự cố P3 (same-as link): [aw_vault/note.md](aw_vault/note.md).

## Mục lục

- [Kiến trúc tổng thể](#kiến-trúc-tổng-thể)
- [Công nghệ](#công-nghệ)
- [Cấu trúc thư mục](#cấu-trúc-thư-mục)
- [7 nguồn dữ liệu](#7-nguồn-dữ-liệu)
- [Các tầng dbt](#các-tầng-dbt)
- [Information marts & semantic layer](#information-marts--semantic-layer)
- [Bắt đầu nhanh (DuckDB)](#bắt-đầu-nhanh-duckdb)
- [Kịch bản ngày & sự cố production](#kịch-bản-ngày--sự-cố-production)
- [Kiểm thử & chấm điểm](#kiểm-thử--chấm-điểm)
- [Chạy trên Snowflake](#chạy-trên-snowflake)
- [Chạy bằng Airflow (Astro)](#chạy-bằng-airflow-astro)
- [Power BI](#power-bi)

## Kiến trúc tổng thể

```
data/*.csv ──► simulate.py ──► lab.duckdb (schema erp, crm, shop, reseller, wms, rma, ref)
                                  │                          │
                                  │                          └─► load_snowflake.py ──► Snowflake AWV_*  (user INGEST)
                                  ▼                                                          │
        dbt + automate_dv (target dev: DuckDB │ target snowflake: Snowflake, user DBT) ◄─────┘
        staging → raw_vault → business_vault → information_marts
                                                     │
                       ┌─────────────────────────────┼──────────────────────────────┐
                       ▼                             ▼                              ▼
            check.py (chấm target dev)   MetricFlow semantic layer      Power BI (user VISUALIZE, chỉ đọc mart)

Airflow (Astro + Cosmos) chạy chính dbt project này theo 4 task group = 4 tầng.
```

## Công nghệ

| Thành phần | Vai trò |
|---|---|
| **dbt-core** + **automate_dv 0.11.5** | Transformation; sinh hub / link / sat / eff_sat / ma_sat / PIT |
| **dbt_utils** | Date spine, generate_series (cross-database) |
| **DuckDB** | Database lab cục bộ (`aw_vault/lab.duckdb`), target `dev`, dùng để chấm bài |
| **Snowflake** | Target `snowflake`, phân quyền 3 user / 3 role / 3 warehouse |
| **MetricFlow** | Semantic model + metric trên information marts |
| **Airflow (Astro Runtime) + astronomer-cosmos** | Điều phối dbt theo tầng |
| **Power BI** | Báo cáo trên mart Snowflake (`adventure_works.pbix`) |
| **uv** | Quản lý Python 3.13 và dependency cho môi trường local |

## Cấu trúc thư mục

```
adventure_works/
├── README.md                 ← file này (tổng quan)
├── adventure_works.pbix      ← báo cáo Power BI
├── data/                     ← dữ liệu gốc AdventureWorks (calendar, customers, products, sales, returns, territories...)
└── aw_vault/                 ← vừa là dbt project, vừa là Astro project
    ├── README.md             ← tài liệu chi tiết (danh mục model, contract chấm bài)
    ├── note.md               ← ghi chú schema change + case P3
    ├── models/
    │   ├── staging/          ← _sources.yml, stg_<nguồn>__<bảng>.sql (hard rules)
    │   ├── raw_vault/
    │   │   ├── stage/        ← *_hashed (automate_dv.stage), *_latest
    │   │   ├── hub/          ← 7 hub
    │   │   ├── link/         ← 7 link + 1 non-historized link + 2 same-as link
    │   │   ├── sat/          ← 15 satellite (thường, multi-active, effectivity, status tracking)
    │   │   └── ref/          ← ref_fx_rates
    │   ├── business_vault/
    │   │   ├── as_of_dates.sql
    │   │   ├── pit/          ← pit_customer, pit_order, pit_product, pit_reseller
    │   │   ├── bridge/       ← bridge_order_line, bridge_customer_order, bridge_order_shipment, bridge_return_order_product
    │   │   ├── bsat/         ← business satellite (party, territory, status, amount, product resolved...)
    │   │   └── soft_rule/    ← bv_fx_rate_range, bv_fx_rate_daily
    │   └── information_marts/← dim_*, fct_*, _semantic_models.yml, _metrics.yml
    ├── tests/                ← singular test (assert_* = error, warn_* = cảnh báo)
    ├── macros/               ← automate_dv_duckdb.sql: shim để automate_dv chạy trên DuckDB
    ├── scripts/
    │   ├── simulate.py       ← giả lập 7 nguồn theo ngày (reset / next / goto / status)
    │   ├── check.py          ← chấm mart + raw vault, đáp án tính thẳng từ nguồn
    │   ├── replay.sh         ← reset → từng ngày (build + runbook) → chấm
    │   ├── load_snowflake.py ← đẩy raw của ngày hiện tại lên Snowflake
    │   ├── snowflake_setup.sql ← tạo database, warehouse, role, user trên Snowflake
    │   └── hooks/            ← runbook after_day_<N>.sh (backfill, full-refresh...)
    ├── dags/dbt_aw_vault.py  ← 2 DAG Airflow (DuckDB, Snowflake)
    ├── Dockerfile, docker-compose.override.yml, requirements.txt, packages.txt  ← Astro
    ├── secrets/              ← rsa_key.p8 (bị loại khỏi git & image)
    ├── dbt_project.yml, profiles.yml, packages.yml
    └── pyproject.toml, uv.lock, requirements-local.txt  ← môi trường local (uv)
```

## 7 nguồn dữ liệu

`simulate.py` đọc `data/*.csv` và sinh tất định (seed cố định) 7 hệ thống nguồn:

| Schema | Hệ thống | Kiểu nạp | Business key | Thách thức Data Vault |
|---|---|---|---|---|
| `erp` | ERP sản xuất | Trạng thái hiện tại, ghi đè | `product_key`, `product_sku`, `territory_code` | SKU dùng chung giữa các nguồn nhưng có thể đổi mã |
| `crm` | CRM khách hàng | Extract đầy đủ mỗi ngày, append | `customer_code` | Phát hiện xoá cứng, nhiều địa chỉ / khách, territory có hiệu lực |
| `shop` | Web store OLTP | `accounts`, `orders` ghi đè; `order_lines` append | `web_account_id`, `order_number` | Đơn chỉ biết tài khoản web; mã khách CRM điền trễ 1 ngày; tài khoản alias |
| `reseller` | Cổng đại lý B2B | File tuần, append | `reseller_code`, `order_ref` | Dữ liệu trễ tới 7 ngày; territory đại lý có ngày hiệu lực |
| `wms` | Kho / vận chuyển | Log sự kiện, at-least-once | `event_id`, `order_ref` | Sự kiện trùng, sự kiện tới trước đơn |
| `rma` | CSKH / trả hàng | Ghi đè trạng thái | `ticket_id` | Ticket trỏ tới đơn web + SKU |
| `ref` | Tỷ giá, lịch | Append | `rate_date` + `quote_currency` | Chỉ có tỷ giá ngày làm việc → cần gap-fill |

Tiền của shop / reseller tính theo tiền địa phương (USD, CAD, EUR, GBP, AUD), quy đổi USD bằng tỷ giá ngày làm việc
gần nhất ≤ ngày cần quy đổi.

## Các tầng dbt

| Tầng | Materialization | Schema (dev / Snowflake) | Nội dung |
|---|---|---|---|
| Staging | view | `dev_staging` / `AW_VAULT_STAGING` | Hard rule: đổi tên, trim, lower/upper, ép kiểu; xử lý trùng batch (P1), đổi tên cột nguồn (P2) |
| Hashed stage | view | `dev_raw_vault` / `AW_VAULT_RAW_VAULT` | `automate_dv.stage`: hash key (MD5), hashdiff, `load_datetime`, `record_source` |
| Raw vault | incremental, insert-only | `dev_raw_vault` / `AW_VAULT_RAW_VAULT` | Hub, link, sat, ma_sat, eff_sat, status tracking, same-as link, ref table |
| Business vault | table | `dev_business_vault` / `AW_VAULT_BUSINESS_VAULT` | PIT, bridge, business satellite, soft rule tỷ giá |
| Information marts | table | `dev_information_marts` / `AW_VAULT_INFORMATION_MARTS` | Star schema + semantic layer |

Điểm đáng chú ý:

- **Raw vault**: 7 hub (`customer`, `order`, `product`, `reseller`, `return_ticket`, `territory`, `web_account`);
  link gồm `nh_link_shipment_event` (non-historized), `sal_product` (đổi SKU) và `sal_web_account` (gộp tài khoản);
  satellite gồm `ma_sat_customer_address` (multi-active), `eff_sat_customer_territory` / `eff_sat_reseller_territory`
  (effectivity) và `sat_customer_status_tracking` (phát hiện khách bị xoá khỏi CRM).
- Satellite bật `apply_source_filter` vì nguồn append chứa lại dữ liệu các ngày cũ. `stg_crm__customers` có watermark
  theo `sat_customer_status`.
- **Business vault**: `bridge_order_line` hợp nhất dòng đơn của 2 kênh; `bv_product_same_as` /
  `bv_sat_product_resolved` quy mọi SKU về sản phẩm master; `bv_fx_rate_range` / `bv_fx_rate_daily` gap-fill tỷ giá.
- Toàn bộ SQL dùng macro cross-database (`dbt_utils.date_spine`, `dbt_utils.generate_series`, `dbt.dateadd`...) nên chạy
  được cả DuckDB lẫn Snowflake. `macros/automate_dv_duckdb.sql` chỉ được dùng trên DuckDB (qua `dispatch`).

## Information marts & semantic layer

| Bài | Bảng | Grain | Ghi chú |
|---|---|---|---|
| D1 | `dim_customer` | 1 / khách từng có trong CRM | Email, territory hiện tại, địa chỉ home, `is_deleted` |
| D2 | `dim_product` | 1 / sản phẩm | SKU hiện tại (sau khi đổi mã), giá, danh mục |
| D3 | `dim_reseller` | 1 / đại lý | Territory hiện tại |
| F1 | `fct_order_lines` | 1 / dòng đơn, cả 2 kênh | Territory tại ngày đặt, `amount_usd`, `is_cancelled` |
| F2 | `fct_daily_revenue` | ngày × kênh × territory | Cộng từ F1, bỏ đơn huỷ |
| F3 | `fct_order_fulfillment` | 1 / đơn | `picked_at`, `shipped_at`, `delivered_at` |
| F4 | `fct_returns` | 1 / ticket | `refund_amount_usd` theo tỷ giá ngày hoàn |
| — | `dim_territory`, `dim_calendar` | | Cho semantic layer / BI |
| — | `fct_sales` | 1 / dòng đơn | Gross / discount / net, `net_amount_usd` (sau chiết khấu) |
| — | `fct_shipments` | 1 / sự kiện kho | |
| — | `metricflow_time_spine` | 1 / ngày | Bắt buộc cho MetricFlow |

Semantic layer (`_semantic_models.yml`, `_metrics.yml`):

- **Simple**: `revenue`, `total_quantity`, `total_gross_amount`, `total_discount_amount`, `total_net_amount`,
  `order_line_count`, `avg_discount_pct`, `return_quantity`, `total_refund_amount`, `total_refund_amount_usd`,
  `return_ticket_count`, `shipment_event_count`
- **Ratio**: `average_order_value`, `discount_rate`, `avg_refund_per_return`
- **Cumulative**: `cumulative_revenue`, `mtd_revenue`

## Bắt đầu nhanh (DuckDB)

Cần [uv](https://docs.astral.sh/uv/) (tự cài Python 3.13 theo `.python-version`).

```bash
cd aw_vault
uv sync && source .venv/bin/activate      # Windows: .venv\Scripts\activate
export DBT_PROFILES_DIR=.
export DBT_TARGET=dev                     # QUAN TRỌNG: profiles.yml mặc định target là snowflake
dbt deps

python scripts/simulate.py reset          # tạo lab.duckdb, nạp ngày 0 (lịch sử 01/01 → 30/11/2021)
dbt build                                 # build toàn bộ vault + mart
python scripts/check.py                   # chấm điểm
```

Mỗi "ngày" làm việc:

```bash
python scripts/simulate.py next           # sang ngày kế tiếp (tối đa ngày 12)
dbt build                                 # vault nạp tiếp (incremental, insert-only)
python scripts/check.py                   # chấm tất cả
python scripts/check.py F1 P3             # hoặc chỉ chấm vài bài; --list để xem danh sách
python scripts/simulate.py status         # xem đã xảy ra những gì
```

Khi sửa model raw vault (đổi hash key, thêm satellite...), chạy lại cả chuỗi ngày để chắc vault vẫn đúng theo thời gian:

```bash
./scripts/replay.sh 6                     # ngày 0 → 6 (giai đoạn xây dựng)
./scripts/replay.sh 12                    # gồm cả giai đoạn sự cố
./scripts/replay.sh 6 -s +fct_order_lines # tham số sau N truyền thẳng cho dbt build
```

`simulate.py goto N` nhảy thẳng tới ngày N nhưng vault không thấy các ngày ở giữa, chỉ dùng để xem dữ liệu.
Runbook vận hành từng ngày đặt ở `scripts/hooks/after_day_<N>.sh` (chmod +x), `replay.sh` tự chạy sau `dbt build`.

## Kịch bản ngày & sự cố production

Ngày N tương ứng ngày nghiệp vụ 30/11/2021 + N; connector nạp dữ liệu ngày d lúc 06:00 sáng d+1.

| Ngày | Chuyện xảy ra |
|---|---|
| 0 | Nạp ban đầu: lịch sử 01/01 → 30/11/2021 |
| 1–6 | Giai đoạn xây dựng: đổi giá, khách đổi email / địa chỉ / territory, GDPR xoá khách, cuối tuần không có tỷ giá, file đại lý tuần về trễ |
| 7–12 | 6 sự cố production (chi tiết bị giấu, xem bằng `simulate.py status --reveal`) |

Tình trạng xử lý sự cố:

| Sự cố | Ngày | Vấn đề | Cách xử lý | Trạng thái |
|---|---|---|---|---|
| P1 | 7 | Connector shop nạp 1 batch 2 lần → dòng trùng y hệt | `SELECT DISTINCT` trong `stg_shop__orders`, `stg_shop__order_lines` | Đã xử lý |
| P2 | 8 | CRM đổi tên cột `email` → `email_address` | `stg_crm__customers` dò cột có trong nguồn, giữ tên chuẩn `email` | Đã xử lý |
| P3 | 9 | Shop gộp tài khoản alias (`merged_into_account_id`) | Same-as link `sal_web_account`; `bsat_order_party` quy đơn alias về khách của tài khoản chính. Test cảnh báo `warn_duplicate_web_accounts`, `warn_orphan_accounts_match_crm` | Đã xử lý |
| P4 | 10 | ERP đổi mã SKU (`erp.sku_changes`) | Same-as link `sal_product` → `bv_product_same_as` / `bv_sat_product_resolved`; `fct_returns` có `master_product_hk` | Đã xử lý |
| P5 | 11–12 | Lỗi giá đơn GB, ngày 12 restate | — | Chưa xử lý |
| P6 | 12 | WMS gửi lại sự kiện / `event_id` NULL; file đại lý v2 | — | Chưa xử lý |

## Kiểm thử & chấm điểm

- **Generic test** (unique, not_null, relationships, accepted_values...) khai báo trong các file `_*.yml` của từng tầng.
- **Singular test** trong `aw_vault/tests/`:

| Test | Mức | Kiểm tra |
|---|---|---|
| `assert_bridge_order_line_no_dual_channel` | error | Một dòng đơn không thuộc cả 2 kênh |
| `assert_fct_sales_net_amount_non_negative` | error | `net_amount`, `net_amount_usd` không âm |
| `assert_fx_no_nulls_after_gap_fill` | error | `bv_fx_rate_daily` không còn NULL |
| `assert_pit_no_future_satellite_version` | error | PIT không trỏ tới phiên bản sat ở tương lai |
| `assert_sat_loaded_after_hub` | error | Sat không nạp sớm hơn hub cha |
| `warn_duplicate_web_accounts` | warn | Nhiều tài khoản web cùng email chuẩn hoá (bỏ `+alias`) |
| `warn_orphan_accounts_match_crm` | warn | Tài khoản chưa có mã CRM nhưng email khớp khách CRM |

- **`check.py`** chấm trên target dev (DuckDB), so mart với đáp án tính thẳng từ dữ liệu nguồn:
  D1–D3, F1–F4 (mart), V1–V3 (toàn vẹn raw vault), P1–P6 (mỗi sự cố một bài, SKIP tới khi đến ngày đó).

## Chạy trên Snowflake

### 1. Khởi tạo tài khoản (một lần)

Chạy [aw_vault/scripts/snowflake_setup.sql](aw_vault/scripts/snowflake_setup.sql) bằng `ACCOUNTADMIN` trong Snowsight
(chạy lại nhiều lần được). Script tạo database `ADVENTUREWORKS` và phân quyền tối thiểu:

| User | Role | Warehouse | Được làm gì |
|---|---|---|---|
| `INGEST` | `LOADER` | `LOAD_WH` | `load_snowflake.py`: ghi raw vào `AWV_*` (key-pair) |
| `DBT` | `TRANSFORM` | `COMPUTE_WH` | dbt / Airflow: đọc `AWV_*`, ghi các schema `AW_VAULT_*` (key-pair) |
| `VISUALIZE` | `REPORTER` | `REPORT_WH` | BI: chỉ đọc `AW_VAULT_INFORMATION_MARTS` (mật khẩu, đặt riêng bằng `ALTER USER`) |

Các warehouse đều XSMALL, tự tắt sau 60 giây. Private key (PKCS#8) đặt ở `aw_vault/secrets/rsa_key.p8`.

### 2. Nạp raw và build

```bash
cd aw_vault
python scripts/load_snowflake.py --dry-run   # xem sẽ nạp bảng nào, bao nhiêu dòng
python scripts/load_snowflake.py             # ghi đè raw ngày hiện tại lên ADVENTUREWORKS.AWV_ERP, AWV_CRM, ...
dbt build --target snowflake

TARGET=snowflake ./scripts/replay.sh 12      # cả chuỗi ngày trên Snowflake (tốn credit; bỏ qua check.py)
```

### 3. Biến môi trường

| Biến | Mặc định | Dùng cho |
|---|---|---|
| `DBT_TARGET` | `snowflake` | Target mặc định của dbt (`dev` cho DuckDB) |
| `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_DATABASE` | — / `ADVENTUREWORKS` | dbt và loader |
| `SNOWFLAKE_USER`, `SNOWFLAKE_ROLE`, `SNOWFLAKE_WAREHOUSE` | `DBT` / `TRANSFORM` / `COMPUTE_WH` | dbt |
| `SNOWFLAKE_LOADER_USER`, `SNOWFLAKE_LOADER_ROLE`, `SNOWFLAKE_LOADER_WAREHOUSE` | `INGEST` / `LOADER` / `LOAD_WH` | `load_snowflake.py` |
| `SNOWFLAKE_PRIVATE_KEY_PATH`, `SNOWFLAKE_PRIVATE_KEY_PASSPHRASE` | `secrets/rsa_key.p8` / — | Key-pair |
| `AW_RAW_SCHEMA_PREFIX` | `AWV_` | Tiền tố schema raw trên Snowflake |
| `DUCKDB_PATH` | `lab.duckdb` | Đường dẫn DuckDB (Airflow đặt đường dẫn tuyệt đối) |

VS Code (extension dbt) đọc biến từ `aw_vault/.env` (xem `.vscode/settings.json`); `aw_vault/.env.vscode` là mẫu.

## Chạy bằng Airflow (Astro)

`aw_vault/` vừa là dbt project vừa là project Astro: Airflow chạy **chính** code dbt này qua Cosmos, mỗi tầng là
một task group (`staging → raw_vault → business_vault → information_marts`).

```bash
cd aw_vault
astro dev start            # build image (dbt vào /opt/dbt_venv, dbt deps + dbt parse) rồi mở http://localhost:8080
astro dev restart          # sau khi sửa model/macro: code nằm trong image nên phải build lại
```

| DAG | Làm gì |
|---|---|
| `aw_vault_duckdb` | `dbt build` target dev vào `lab.duckdb` (mount từ máy, `check.py` chấm được ngay). `max_active_tasks=1` |
| `aw_vault_snowflake` | `load_snowflake.py` đẩy raw lên Snowflake, rồi `dbt build --target snowflake` |

- Cả 2 DAG chạy tay (`schedule=None`): "ngày" của lab do `simulate.py next` quyết định.
- DuckDB chỉ cho 1 tiến trình ghi: đóng DBeaver / dbt local trước khi trigger DAG.
- `docker-compose.override.yml` chỉ mount dữ liệu (`lab.duckdb`, `secrets/` read-only) vào scheduler.
- `requirements.txt` là package của image Airflow; môi trường local (uv) dùng `pyproject.toml` / `requirements-local.txt`.

## Power BI

`adventure_works.pbix` là báo cáo trên mart Snowflake (`ADVENTUREWORKS.AW_VAULT_INFORMATION_MARTS`). User dành cho BI
là `VISUALIZE` (role `REPORTER`, chỉ đọc mart). Hiện báo cáo mới có 1 trang, dùng `FCT_SALES` (`GROSS_AMOUNT`).
Trước khi refresh cần build mart trên Snowflake và đặt mật khẩu cho `VISUALIZE`.
