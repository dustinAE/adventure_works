![stuck ở multi active](image.png)

# Xử lý thay đổi schema (schema change) từ nguồn

> **Lưu ý:** `on_schema_change` **chỉ có tác dụng với model `incremental`**.
> Model `view` / `table` build lại mỗi lần chạy nên không bị ảnh hưởng.
> Trong project này chỉ có tầng `raw_vault` (hub, link, sat, ref) là incremental;
> `business_vault` và `information_marts` là `table`.
> Mặc định nếu không khai báo: `on_schema_change: ignore`.

**Nguyên tắc:** xử lý thay đổi schema ở **staging** (`col_or_null`, `COALESCE`, `CAST`)
để vault hầu như không thấy thay đổi. `on_schema_change` chỉ là lớp bảo vệ cuối.

## 1. Các giá trị của `on_schema_change`

| Giá trị | Staging có cột mới | Staging mất cột | Dùng cho raw vault? |
|---|---|---|---|
| `ignore` (mặc định) | Bỏ qua, cột mới không vào bảng | INSERT báo lỗi | Được, nhưng dễ mất dữ liệu mới mà không biết |
| `fail` | Dừng, báo lỗi | Dừng, báo lỗi | **Hub / link / ref** |
| `append_new_columns` | Thêm cột, dòng cũ = NULL | Giữ cột cũ, dòng mới = NULL | **Sat** |
| `sync_all_columns` | Thêm cột | **DROP cột trong bảng** | **KHÔNG BAO GIỜ**: xoá mất lịch sử |

## 2. Xử lý theo từng trường hợp

### 2.1. Nguồn mất cột → staging `SELECT` lỗi
- **Cột quan trọng** (business key, cột tính hash key, `_loaded_at`, `_extract_date`):
  để dbt báo lỗi, báo cho bên nguồn, sửa xong thì backfill ngày đó (`scripts/hooks/`).
- **Cột không quan trọng** (`address_line1`, `city`...): dùng macro `col_or_null`,
  mất cột thì trả về NULL và ghi cảnh báo ra log.

`macros/col_or_null.sql`:
```sql
{% macro col_or_null(relation, column_name, data_type='varchar') %}
  {%- if execute -%}
    {%- set cols = adapter.get_columns_in_relation(relation)
                   | map(attribute='name') | map('lower') | list -%}
    {%- if column_name | lower in cols -%}
      {{ column_name }}
    {%- else -%}
      {{ log("WARN: " ~ relation ~ " mất cột " ~ column_name ~ " -> NULL", info=True) }}
      CAST(NULL AS {{ data_type }})
    {%- endif -%}
  {%- else -%}
    {{ column_name }}
  {%- endif -%}
{% endmacro %}
```

Dùng trong staging:
```sql
{% set src = source('crm', 'customer_addresses') %}
TRIM(customer_code) AS customer_code,                              -- quan trọng: để lỗi
TRIM({{ col_or_null(src, 'address_line1') }}) AS address_line1,    -- không quan trọng: NULL
```

### 2.2. Nguồn thêm cột mới
- Staging `SELECT` từng cột cụ thể nên cột mới **không tự chảy vào**. Đây là điều tốt vì mình kiểm soát được.
- Muốn đưa vào sat: thêm cột vào staging, sat dùng `append_new_columns` (dòng cũ = NULL).
- Nếu không muốn đụng sat cũ: tạo **sat mới** chỉ chứa cột mới.

### 2.3. Đổi kiểu dữ liệu (vd `int` → `varchar`)
- `fail` và `append_new_columns` không xử lý. `sync_all_columns` có ALTER kiểu cột nhưng không dùng cho raw vault.
- Cách đúng: **ép kiểu rõ ràng ở staging** (hard rule), vd `CAST(x AS DECIMAL(18,4))`, để kiểu dữ liệu trong vault luôn ổn định.

### 2.4. Đổi tên cột
- Bản chất là mất một cột và thêm một cột. Xử lý ở staging:
  ```sql
  COALESCE({{ col_or_null(src, 'postal_code') }}, {{ col_or_null(src, 'zip_code') }}) AS postal_code
  ```

## 3. Bẫy hashdiff (riêng Data Vault)

Cột trong `hashdiff` bị đổi thành NULL, hoặc thêm/bớt cột trong `hashdiff`
→ hashdiff của **mọi** bản ghi thay đổi → sat chèn phiên bản mới cho toàn bộ key, dù dữ liệu thật không đổi.
- Cột mất **tạm thời**: nên để `fail`, chờ nguồn sửa. Nếu dùng NULL thì sat bị 2 lần thay đổi giả (lúc mất và lúc cột quay lại).
- Cột mất **vĩnh viễn**: chấp nhận thay đổi hàng loạt một lần, hoặc cách sạch hơn là đóng sat cũ và tạo sat mới với bộ cột mới.

## 4. Chặn `--full-refresh` nhầm trên raw vault

Nguồn là dữ liệu từng ngày (delta): full refresh raw vault = **mất toàn bộ lịch sử**.

## 5. Cấu hình đề xuất (`dbt_project.yml`)

```yaml
models:
  aw_vault:
    raw_vault:
      +materialized: incremental
      +schema: raw_vault
      +on_schema_change: fail                   # hub, link, ref: báo lỗi
      +full_refresh: false                      # chặn --full-refresh nhầm
      stage:
        +materialized: view
      sat:
        +apply_source_filter: true
        +on_schema_change: append_new_columns   # sat được phép thêm cột
```
