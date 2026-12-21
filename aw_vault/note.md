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


# Case P3 (ngày 9): gộp tài khoản trùng → same-as link

## 1. Nghiệp vụ: chuyện gì xảy ra

- Mỗi khách có **1 tài khoản chính** trên shop (vd `WA101`, `an@mail.com`).
  Sáng hôm sau 02:00 shop đồng bộ CRM → điền `crm_customer_code = C001`.
- Một số khách đăng ký **thêm tài khoản alias** (vd `WA205`, `an+shop@mail.com`) và đặt một số đơn bằng nó.
  Shop **không bao giờ** đồng bộ CRM cho alias → `crm_customer_code` của alias **luôn NULL**.
  → Đơn của alias không có khách (`customer_code = NULL` trong fact).
- **Ngày 9, 03:00**, job gộp tài khoản của **shop** chạy.

## 2. Sự kiện xảy ra trên bảng nào

**Chỉ bảng `shop.accounts`** (bảng ghi đè, 1 dòng / tài khoản, không lưu lịch sử):

| web_account_id | crm_customer_code | account_status | merged_into_account_id (cột MỚI) |
|---|---|---|---|
| WA101 | C001 | active | NULL |
| WA205 | NULL (vẫn NULL) | **merged** | **WA101** |

- Schema đổi: thêm cột `merged_into_account_id` (**chỉ có từ ngày 9**).
- Shop **không** điền C001 vào WA205, **không** xoá WA205.
- `shop.orders` **không đổi**: đơn S900 vẫn trỏ `WA205`.
- `crm.customers` **không đổi**.

→ Muốn biết khách của đơn S900 phải tự đi: `S900 → WA205 → merged_into WA101 → C001`.

## 3. Vì sao P3 fail

Code cũ (`bsat_order_party`): `đơn → tài khoản → crm_customer_code` → `S900 → WA205 → NULL`.

Gốc lỗi: `stg_shop__accounts` chỉ `SELECT` các cột cũ → `merged_into_account_id` **bị bỏ ngay ở staging**,
các tầng sau không bao giờ biết "205 là 101".

## 4. Hashdiff vs same-as link (bản chất)

| Tình huống | Data Vault xử lý |
|---|---|
| Cùng key, thông tin đổi (email mới) | **Tự xử lý**: hashdiff đổi → sat thêm dòng |
| Key mới hoàn toàn | **Tự xử lý**: hub thêm dòng |
| **Khác key nhưng cùng 1 người** (alias) | **Không tự biết**: nguồn phải báo → lưu vào **same-as link** |

Hashdiff chỉ so **các phiên bản của cùng 1 key** (`ccc` hôm nay vs `ccc` hôm qua), không bao giờ so `bbb` với `ccc`.

## 5. Phát hiện trùng khi nguồn chưa báo (test cảnh báo)

`test unique` trên `web_account_id` vẫn pass vì 101 ≠ 205 → phải so theo **email chuẩn hoá** (bỏ phần `+tag`):

```sql
-- tests/warn_duplicate_web_accounts.sql
{{ config(severity='warn') }}
select
    regexp_replace(lower(trim(email)), '\+[^@]*@', '@') as email_norm,
    count(*) as n_accounts,
    min(web_account_id) as account_1,
    max(web_account_id) as account_2
from {{ ref('stg_shop__accounts') }}
where email is not null
group by 1
having count(*) > 1
```

Các lớp phát hiện khác:
- `accepted_values` trên `account_status` → bắt giá trị mới `merged`.
- Kiểm tra cột nguồn → bắt cột mới `merged_into_account_id`.
- Theo dõi tỉ lệ đơn có `customer_code` NULL trong fact.
- Đối soát số đơn **theo từng khách** giữa mart và nguồn.

## 6. Các bước fix

### Bước 1: staging `stg_shop__accounts.sql`: thêm cột, kiểm tra cột có tồn tại

```sql
{%- set src_cols = [] -%}
{%- if execute -%}
    {%- set src_cols = adapter.get_columns_in_relation(source('shop','accounts'))
                       | map(attribute='name') | map('lower') | list -%}
{%- endif -%}
...
    TRIM(web_account_id) AS web_account_id,              -- GIỮ NGUYÊN, không ghi đè
    {% if 'merged_into_account_id' in src_cols -%}
    TRIM(merged_into_account_id)
    {%- else -%}
    CAST(NULL AS VARCHAR)
    {%- endif %} AS merged_into_account_id,
```

### Bước 2: hashed stage `stg_shop__accounts_hashed.sql` (KHÔNG phải orders)

```yaml
hashed_columns:
  web_account_hk: web_account_id
  customer_hk: crm_customer_code
  link_account_customer_hk: [web_account_id, crm_customer_code]
  master_web_account_hk: merged_into_account_id                  # thêm
  sal_web_account_hk: [web_account_id, merged_into_account_id]   # thêm
  web_account_hashdiff:
    is_hashdiff: true
    columns: [email, display_name, crm_customer_code, account_status]   # giữ nguyên
```

Ý nghĩa 2 dòng thêm:
- `master_web_account_hk`: hash key của **tài khoản chính**. Cùng hàm hash với `web_account_hk`
  → hash(WA101) ở đây **bằng** `web_account_hk` của dòng WA101 → join được. Chưa gộp thì NULL.
- `sal_web_account_hk`: khoá chính của **cặp** "205 → 101" (giống `link_account_customer_hk`).
  Cặp xuất hiện lại ở lần nạp sau → link không chèn trùng.

### Bước 3: raw vault: tạo `models/raw_vault/link/sal_web_account.sql`

```sql
{{ automate_dv.link(
    src_pk = 'sal_web_account_hk',
    src_fk = ['web_account_hk', 'master_web_account_hk'],
    src_ldts = 'load_datetime',
    src_source = 'record_source',
    source_model = 'stg_shop__accounts_hashed'
) }}
```

Link bỏ qua dòng có FK NULL → chỉ chứa các cặp alias → chính:

| sal_web_account_hk | web_account_hk | master_web_account_hk |
|---|---|---|
| hash(WA205+WA101) | hash(WA205) | hash(WA101) |

### Bước 4: business vault `bsat_order_party.sql`: dùng khách của tài khoản chính

```sql
, shop_party as (
    select
        lac.order_hk,
        'web' as channel,
        coalesce(master.crm_customer_code, wa.crm_customer_code) as customer_code,
        cast(null as varchar) as reseller_code
    from {{ ref('link_order_account') }} as lac
    left join {{ ref('sal_web_account') }} as sal
        on sal.web_account_hk = lac.web_account_hk
    left join web_account_laster as wa
        on wa.web_account_hk = lac.web_account_hk
    left join web_account_laster as master
        on master.web_account_hk = sal.master_web_account_hk
)
```

Mart `fct_order_lines` **không cần sửa** (vẫn lấy `customer_code` từ `bsat_order_party`).

### Bước 5: build và chấm

```bash
dbt build --select stg_shop__accounts+
python scripts/check.py P3
python scripts/check.py          # chạy hết, chắc chắn không làm hỏng bài khác
```

## 7. Phân vai theo tầng

| Tầng | Vai trò trong P3 |
|---|---|
| Nguồn (shop) | **Bắt trùng**: job gộp, ghi `merged_into_account_id` |
| Staging | **Đọc** cột mới (có kiểm tra tồn tại), không đổi ID gốc |
| Raw vault | **Lưu** quan hệ gộp vào same-as link, giữ nguyên dữ liệu như nguồn gửi |
| Business vault | **Dùng** quan hệ gộp: quy đơn của alias về khách của tài khoản chính (luật nghiệp vụ) |
| Mart | Không đổi |

## 8. Bẫy đã gặp

- **Gõ nhầm tên cột** trong điều kiện `'merged_info_account_id' in src_cols` → điều kiện luôn sai → cột luôn NULL,
  dbt vẫn pass, **không báo lỗi gì**. Phải query kiểm tra staging sau khi sửa.
- **Thêm hash vào nhầm file** (`stg_shop__orders_hashed`): bảng orders không có cột merged → lỗi.
  Quan hệ gộp là **tài khoản ↔ tài khoản** → thuộc hashed stage của accounts.
- **Không ghi đè** `web_account_id = COALESCE(merged_into_account_id, web_account_id)` ở staging:
  trùng key WA101, sat bị loạn, đơn trỏ WA205 không còn tìm được tài khoản, mất dấu vết nguồn.
  Nếu cần thì thêm **cột mới** `master_web_account_id`.
- **Không thêm** `merged_into_account_id` vào `web_account_hashdiff` → mọi tài khoản bị đổi hashdiff,
  sat chèn phiên bản giả hàng loạt. `account_status` đổi sang `merged` đã đủ để sat ghi nhận.
- Raw vault giữ dữ liệu **đúng như nguồn**; "quy 205 về 101" là **luật nghiệp vụ** → đặt ở business vault.
