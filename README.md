# Adventure Works — Data Vault 2.0 Lab

Dự án thực hành xây dựng **Data Vault 2.0** từ dữ liệu giả lập AdventureWorks Cycles với 7 hệ thống nguồn khác nhau.

## Tổng quan

Toàn bộ pipeline đi theo kiến trúc Data Vault 2.0 chuẩn:

```
data/*.csv ──► simulate.py ──► lab.duckdb (7 schema nguồn)
                                   │
                                   ▼
                  dbt + automate_dv:
                  staging → raw_vault → business_vault → information_marts
                                                              │
                                                              ▼
                                                    check.py (chấm điểm)
```

**Công nghệ sử dụng:**
- **dbt** — transformation framework
- **automate_dv** — tự động sinh code Data Vault (hub, link, satellite)
- **DuckDB** — database phát triển cục bộ (không cần cài đặt server)
- **Snowflake** — target production (tuỳ chọn)
- **uv** — quản lý Python và dependencies

## Cấu trúc dự án

```
adventure_works/
└── aw_vault/
    ├── models/
    │   ├── staging/              # Hard rules: đổi tên, ép kiểu, trim, chuẩn hoá
    │   ├── raw_vault/
    │   │   ├── stage/            # Hashed staging cho automate_dv
    │   │   ├── hub/              # 7 hub: customer, order, product, reseller, return_ticket, territory, web_account
    │   │   ├── link/             # 9 link: quan hệ giữa các hub
    │   │   ├── sat/              # 15 satellite: thuộc tính, trạng thái, effectivity, multi-active
    │   │   └── ref/              # Reference: tỷ giá ngoại tệ
    │   ├── business_vault/
    │   │   ├── pit/              # Point-in-Time: customer, order, product, reseller
    │   │   ├── bridge/           # Bridge: customer_order, order_line, order_shipment, return_order_product
    │   │   ├── bsat/             # Business satellite: quy đổi USD, territory hiện tại, giá resolved
    │   │   └── soft_rule/        # Soft rules: gap-fill tỷ giá
    │   └── information_marts/    # Star schema: dim + fact tables
    ├── scripts/
    │   ├── simulate.py           # Giả lập 7 nguồn dữ liệu theo ngày
    │   ├── check.py              # Chấm điểm mart so với đáp án
    │   ├── replay.sh             # Chạy lại toàn bộ chuỗi ngày
    │   ├── load_snowflake.py     # Đẩy dữ liệu raw lên Snowflake
    │   └── hooks/                # Runbook cho từng ngày (backfill, full-refresh...)
    ├── macros/                   # Shim để automate_dv chạy trên DuckDB
    ├── tests/                    # Data tests tuỳ chỉnh
    ├── seeds/
    ├── dbt_project.yml
    ├── profiles.yml
    ├── packages.yml
    └── pyproject.toml
```

## 7 nguồn dữ liệu

| Schema | Hệ thống | Kiểu nạp | Business key |
|---|---|---|---|
| `erp` | ERP sản xuất | Ghi đè trạng thái hiện tại | `product_key`, `product_sku`, `territory_code` |
| `crm` | CRM khách hàng | Extract đầy đủ, append | `customer_code` |
| `shop` | Web store OLTP | Ghi đè + append | `web_account_id`, `order_number` |
| `reseller` | Cổng đại lý B2B | File tuần, append | `reseller_code`, `order_ref` |
| `wms` | Kho / vận chuyển | Log sự kiện, at-least-once | `event_id`, `order_ref` |
| `rma` | CSKH / trả hàng | Ghi đè trạng thái | `ticket_id` |
| `ref` | Tỷ giá, lịch | Append | `rate_date` + `quote_currency` |

## Information Marts

| Bảng | Mô tả |
|---|---|
| `dim_customer` | Khách hàng CRM với territory hiện tại, trạng thái xoá |
| `dim_product` | Sản phẩm với giá, danh mục |
| `dim_reseller` | Đại lý với territory hiện tại |
| `dim_territory` | Vùng bán hàng |
| `dim_calendar` | Lịch |
| `fct_sales` | Dòng đơn hàng cả 2 kênh (web + reseller), quy đổi USD |
| `fct_shipments` | Thời điểm picked / shipped / delivered |
| `fct_returns` | Ticket trả hàng, hoàn tiền USD |

## Bắt đầu nhanh

Cần [uv](https://docs.astral.sh/uv/) (tự cài Python 3.13 theo `.python-version`).

```bash
cd aw_vault
uv sync && source .venv/bin/activate
export DBT_PROFILES_DIR=.
dbt deps

# Tạo database, nạp ngày 0 (lịch sử 01/01 → 30/11/2021)
python scripts/simulate.py reset

# Build vault
dbt build

# Chấm điểm
python scripts/check.py
```

## Quy trình hàng ngày

```bash
python scripts/simulate.py next       # Sang ngày kế tiếp
dbt build                             # Build vault (incremental)
python scripts/check.py               # Chấm điểm
python scripts/simulate.py status     # Xem chuyện gì đã xảy ra
```

## Chạy lại toàn bộ chuỗi ngày

Khi sửa model raw vault (đổi hash key, thêm satellite...), cần chạy lại cả chuỗi:

```bash
./scripts/replay.sh 6     # 6 ngày
./scripts/replay.sh 12    # 12 ngày
```

## Chạy trên Snowflake (tuỳ chọn)

```bash
python scripts/load_snowflake.py             # Đẩy raw lên Snowflake
dbt build --target snowflake
TARGET=snowflake ./scripts/replay.sh 12      # Cả chuỗi trên Snowflake
```

Cấu hình qua biến môi trường: `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`, `SNOWFLAKE_ROLE`, `SNOWFLAKE_WAREHOUSE`, `SNOWFLAKE_DATABASE`, `SNOWFLAKE_PRIVATE_KEY_PATH`.

## Chạy bằng Airflow (Astro)

`aw_vault/` vừa là dbt project vừa là project Astro: Airflow chạy **chính** code dbt này, không có bản copy nào khác.

```bash
cd aw_vault
astro dev start            # build image (cài dbt vào /opt/dbt_venv, dbt deps + dbt parse) rồi mở http://localhost:8080
astro dev restart          # sau khi sửa model/macro: code nằm trong image nên phải build lại
```

| DAG | Làm gì |
|---|---|
| `aw_vault_duckdb` | `dbt build` target dev vào `lab.duckdb` (mount từ máy, nên `check.py` chấm được ngay) |
| `aw_vault_snowflake` | `scripts/load_snowflake.py` đẩy raw lên Snowflake, rồi `dbt build --target snowflake` |

- Cả 2 DAG chạy tay (`schedule=None`): "ngày" của lab do `simulate.py next` quyết định.
- DuckDB chỉ cho 1 tiến trình ghi: đóng DBeaver / dbt local trước khi trigger DAG.
- Snowflake: đặt private key vào `aw_vault/secrets/rsa_key.p8` (bị loại khỏi git và image, chỉ mount lúc chạy).
- `requirements.txt` là package của môi trường Airflow; môi trường local (uv) xem `pyproject.toml` / `requirements-local.txt`.
