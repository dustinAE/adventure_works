# F1 `fct_order_lines`: hướng dẫn tự làm (bridge → bsat → mart)

Mục tiêu: F1 PASS và vẫn đúng qua các ngày 1–12. Đọc từng bước, tự viết, rồi mới mở phần **Đáp án** nếu bí.

---

## 0. Đọc đáp án trước khi viết

Grader nằm ở `scripts/check.py`, hàm `build_truth()` → bảng `t_lines` và `t_fct_order_lines`. Đọc kỹ đoạn này sẽ thấy 6 điều quyết định thiết kế:

| Đáp án làm gì | Hệ quả cho vault |
|---|---|
| Grain `(order_number, line_no)`, mỗi dòng lấy bản `_loaded_at` mới nhất | Grain **không phải** `link_order_line_hk`: hash đó có cả SKU, nên restate đổi SKU hoặc SKU đổi mã ⇒ cùng 1 dòng ra 2 link. Phải dedup theo `(order_hk, line_no)` |
| Đơn web lấy bản mới nhất (`status` bị ghi đè) | `is_cancelled` dựa trên status **mới nhất**, không phải status lúc nạp line |
| `customer_code` = `crm_customer_code` hiện tại của tài khoản (ngày 9 có thêm merge) | Lấy bản mới nhất của `sat_web_account_shop` |
| Territory web: `sales_territory_key` → `erp.territories` | Phải đổi mã qua `sat_territory_erp` |
| Territory reseller: `between valid_from and valid_to`, khoảng đầu bắt đầu từ `1900-01-01` | Dùng `eff_sat_reseller_territory` theo ngày đặt, kéo khoảng đầu về quá khứ |
| FX: ASOF `rate_date <= order_date`, **USD chia 1** | Bảng tỷ giá không có USD ⇒ `inner join` sẽ **mất hết đơn USD**; cuối tuần/ngày 4–5 không có tỷ giá |
| `amount_local = quantity * unit_price` | **Không** trừ `discount_pct` |

---

## 1. Tách vai: bridge vs bsat vs mart

`bridge_order_line` cũ làm lẫn 2 việc: chốt "đâu là 1 dòng đơn" **và** tính nghiệp vụ (`line_amount`, status). Tách ra:

- **Bridge**: chỉ chốt grain + key + chọn phiên bản mới nhất của thuộc tính gốc. Không có quy tắc nghiệp vụ.
- **Bsat**: mỗi quy tắc nghiệp vụ một bsat, gắn vào key của bridge (theo grain của quy tắc đó).
- **Mart**: chỉ join bridge + hub (lấy business key) + các bsat. Không có logic.

Quy tắc: business vault chỉ đọc **raw vault** (hub/link/sat), không đọc staging `stg_*_hashed`.

---

## 2. Bước 1: viết lại `bridge_order_line`

Cột cần ra:

```
link_order_line_hk, order_hk, line_no, product_hk, channel ('web'/'reseller'),
web_account_hk, reseller_hk, order_date, currency_code,
quantity, unit_price, discount_pct, order_status, sales_territory_key, load_datetime
```

Gợi ý:
- Web: `link_order_line` ⋈ `sat_order_line_shop`, dedup `partition by order_hk, line_no order by load_datetime desc`.
- Header web: `sat_order_shop` lấy bản mới nhất theo `order_hk` (dùng `qualify row_number() ...`, chạy được cả DuckDB lẫn Snowflake).
- `web_account_hk`: `link_order_account`. `reseller_hk`: `link_order_reseller`.
- Reseller: header lặp trên từng dòng ⇒ mọi thứ nằm trong `sat_order_line_reseller`.
- `union all` 2 nhánh: cột phải cùng thứ tự, nhánh thiếu thì `cast(null as ...)`.
- yml: bỏ test `line_amount`, thêm `dbt_utils.unique_combination_of_columns: [order_hk, line_no]`.
- Nhớ sửa model cũ đang dùng `line_amount` của bridge (`bsat_order_line_usd`), nếu không build sẽ lỗi.

<details><summary>Đáp án</summary>

```sql
with
web_line as (
    select lol.link_order_line_hk, lol.order_hk, lol.line_no, lol.product_hk,
           sol.quantity, sol.unit_price, sol.load_datetime
    from {{ ref('link_order_line') }} as lol
    inner join {{ ref('sat_order_line_shop') }} as sol
        on lol.link_order_line_hk = sol.link_order_line_hk
    qualify row_number() over (partition by lol.order_hk, lol.line_no
                               order by sol.load_datetime desc, lol.link_order_line_hk) = 1
),
web_order as (
    select order_hk, cast(order_ts as date) as order_date, currency_code, sales_territory_key, status
    from {{ ref('sat_order_shop') }}
    qualify row_number() over (partition by order_hk order by load_datetime desc) = 1
),
web_order_account as (
    select order_hk, web_account_hk
    from {{ ref('link_order_account') }}
    qualify row_number() over (partition by order_hk order by load_datetime desc) = 1
),
web as (
    select l.link_order_line_hk, l.order_hk, l.line_no, l.product_hk, 'web' as channel,
           a.web_account_hk, cast(null as varchar) as reseller_hk,
           o.order_date, o.currency_code, l.quantity, l.unit_price, 0 as discount_pct,
           o.status as order_status, o.sales_territory_key, l.load_datetime
    from web_line as l
    inner join web_order as o on l.order_hk = o.order_hk
    left join web_order_account as a on l.order_hk = a.order_hk
),
reseller_line as (
    select lol.link_order_line_hk, lol.order_hk, lol.line_no, lol.product_hk,
           sor.order_date, sor.currency_code, sor.quantity, sor.unit_price, sor.discount_pct, sor.load_datetime
    from {{ ref('link_order_line') }} as lol
    inner join {{ ref('sat_order_line_reseller') }} as sor
        on lol.link_order_line_hk = sor.link_order_line_hk
    qualify row_number() over (partition by lol.order_hk, lol.line_no
                               order by sor.load_datetime desc, lol.link_order_line_hk) = 1
),
reseller_order as (
    select order_hk, reseller_hk
    from {{ ref('link_order_reseller') }}
    qualify row_number() over (partition by order_hk order by load_datetime desc) = 1
),
reseller as (
    select l.link_order_line_hk, l.order_hk, l.line_no, l.product_hk, 'reseller' as channel,
           cast(null as varchar) as web_account_hk, r.reseller_hk,
           l.order_date, l.currency_code, l.quantity, l.unit_price, l.discount_pct,
           cast(null as varchar) as order_status, cast(null as integer) as sales_territory_key, l.load_datetime
    from reseller_line as l
    left join reseller_order as r on l.order_hk = r.order_hk
)
select * from web
union all
select * from reseller
```
</details>

---

## 3. Bước 2: các bsat

| bsat | Grain | Quy tắc |
|---|---|---|
| `bsat_order_status` | `order_hk` | web: `order_status = 'cancelled'`; reseller: luôn `false` |
| `bsat_order_party` | `order_hk` | web: `crm_customer_code` mới nhất của tài khoản (chưa có ⇒ NULL); reseller: `reseller_code` từ `hub_reseller` |
| `bsat_order_territory` | `order_hk` | web: `sales_territory_key` → `territory_code`; reseller: territory tại ngày đặt |
| `bsat_order_line_amount` | `(order_hk, line_no)` | `amount_local`, `amount_usd` |
| `bv_sat_product_resolved` (đã có) | `original_product_hk` | SKU → `product_key` (qua `sal_product` khi SKU đổi mã) |

Soft rule cần thêm: `soft_rule/bv_fx_rate_range` (tỷ giá dạng khoảng).

### 3a. `bsat_order_status`
Gợi ý: `select distinct` từ bridge là đủ, vì status là thuộc tính cấp đơn.

<details><summary>Đáp án</summary>

```sql
select distinct
    order_hk, channel, order_status,
    coalesce(order_status = 'cancelled', false) as is_cancelled
from {{ ref('bridge_order_line') }}
```
</details>

### 3b. `bsat_order_party`
Vì sao không đi qua `link_account_customer`? Link chỉ thêm, không bao giờ "đóng". Khi tài khoản đổi khách (ngày 9: gộp tài khoản), link cũ vẫn còn ⇒ ra 2 khách. Thuộc tính *hiện tại* thì lấy từ sat.

<details><summary>Đáp án</summary>

```sql
with order_keys as (
    select distinct order_hk, channel, web_account_hk, reseller_hk
    from {{ ref('bridge_order_line') }}
),
web_account as (
    select web_account_hk, nullif(crm_customer_code, '') as crm_customer_code
    from {{ ref('sat_web_account_shop') }}
    qualify row_number() over (partition by web_account_hk order by load_datetime desc) = 1
)
select o.order_hk, o.channel, wa.crm_customer_code as customer_code, hr.reseller_code
from order_keys as o
left join web_account as wa on o.web_account_hk = wa.web_account_hk
left join {{ ref('hub_reseller') }} as hr on o.reseller_hk = hr.reseller_hk
```
</details>

### 3c. `bsat_order_territory`
Gợi ý:
- Eff sat có auto end-dating: khi đại lý chuyển territory, nó chèn thêm 1 bản "đóng" (end_date mới) cho cặp cũ ⇒ lấy **bản mới nhất mỗi `link_reseller_territory_hk`**, rồi dùng `[start_date, end_date)`.
- Khoảng đầu tiên của mỗi đại lý: thay `start_date` bằng `1900-01-01` (đáp án làm vậy).
- Kiểm tra sau ngày 6: RS0001 phải có 2 khoảng nối liền (`US-SW` tới 30/11, `US-C` từ 01/12).

<details><summary>Đáp án</summary>

```sql
with order_keys as (
    select distinct order_hk, channel, reseller_hk, order_date, sales_territory_key
    from {{ ref('bridge_order_line') }}
),
territory_map as (
    select s.sales_territory_key, h.territory_code
    from {{ ref('sat_territory_erp') }} as s
    inner join {{ ref('hub_territory') }} as h on s.territory_hk = h.territory_hk
    qualify row_number() over (partition by s.territory_hk order by s.load_datetime desc) = 1
),
reseller_territory as (
    select e.reseller_hk, h.territory_code,
           cast(e.start_date as date) as start_date, cast(e.end_date as date) as end_date
    from {{ ref('eff_sat_reseller_territory') }} as e
    inner join {{ ref('hub_territory') }} as h on e.territory_hk = h.territory_hk
    qualify row_number() over (partition by e.link_reseller_territory_hk order by e.load_datetime desc) = 1
),
reseller_territory_range as (
    select reseller_hk, territory_code,
           case when row_number() over (partition by reseller_hk order by start_date) = 1
                then date '1900-01-01' else start_date end as valid_from,
           end_date as valid_to
    from reseller_territory
)
select o.order_hk, o.channel,
       case o.channel when 'web' then tm.territory_code
                      when 'reseller' then rt.territory_code end as territory_code
from order_keys as o
left join territory_map as tm
    on o.channel = 'web' and o.sales_territory_key = tm.sales_territory_key
left join reseller_territory_range as rt
    on o.channel = 'reseller' and o.reseller_hk = rt.reseller_hk
   and o.order_date >= rt.valid_from and o.order_date < rt.valid_to
```
</details>

### 3d. `soft_rule/bv_fx_rate_range`
Vì sao không dùng `bv_fx_rate_daily`? Spine của nó chỉ tới `max(rate_date)` ⇒ đơn cuối tuần/ngày 4–5 không có dòng. Dạng khoảng `[rate_date, rate_date kế tiếp)` với `lead()` thì khoảng cuối mở tới 9999. Join range chạy được cả DuckDB lẫn Snowflake (ASOF JOIN thì cú pháp khác nhau). Thêm 1 dòng `USD = 1`.

<details><summary>Đáp án</summary>

```sql
with rates as (
    select quote_currency as currency_code, rate_date, units_per_usd
    from {{ ref('ref_fx_rates') }}
    qualify row_number() over (partition by quote_currency, rate_date order by load_datetime desc) = 1
)
select currency_code, rate_date as valid_from,
       coalesce(lead(rate_date) over (partition by currency_code order by rate_date),
                date '9999-12-31') as valid_to,
       units_per_usd
from rates
union all
select 'USD', date '1900-01-01', date '9999-12-31', 1
```
</details>

### 3e. `bsat_order_line_amount`

<details><summary>Đáp án</summary>

```sql
select b.order_hk, b.line_no, b.currency_code,
       b.quantity * b.unit_price as amount_local,
       fx.units_per_usd,
       round(b.quantity * b.unit_price / fx.units_per_usd, 2) as amount_usd
from {{ ref('bridge_order_line') }} as b
left join {{ ref('bv_fx_rate_range') }} as fx
    on b.currency_code = fx.currency_code
   and b.order_date >= fx.valid_from and b.order_date < fx.valid_to
```
</details>

---

## 4. Bước 3: mart `fct_order_lines`

Khung = bridge; `order_number` từ `hub_order`; mỗi cột còn lại lấy từ đúng 1 bsat.
`product_key`: join `bv_sat_product_resolved` trên `original_product_hk = b.product_hk`.

<details><summary>Đáp án</summary>

```sql
select ho.order_number, b.line_no, b.channel, b.order_date,
       pty.customer_code, pty.reseller_code, ter.territory_code, prd.product_key,
       b.quantity, b.unit_price, b.currency_code,
       amt.amount_local, amt.amount_usd, sts.is_cancelled
from {{ ref('bridge_order_line') }} as b
inner join {{ ref('hub_order') }} as ho on b.order_hk = ho.order_hk
left join {{ ref('bsat_order_party') }} as pty on b.order_hk = pty.order_hk
left join {{ ref('bsat_order_territory') }} as ter on b.order_hk = ter.order_hk
left join {{ ref('bsat_order_status') }} as sts on b.order_hk = sts.order_hk
left join {{ ref('bsat_order_line_amount') }} as amt on b.order_hk = amt.order_hk and b.line_no = amt.line_no
left join {{ ref('bv_sat_product_resolved') }} as prd on b.product_hk = prd.original_product_hk
```
</details>

---

## 5. Chạy và kiểm tra

```bash
dbt build -s +fct_order_lines+
python scripts/check.py F1        # ngày 0: 24715 dòng đơn
./scripts/replay.sh 6             # kiểm tra ngày 4–5 (không có tỷ giá) và ngày 6 (đại lý chuyển territory)
```

Còn để ngỏ (sự cố ngày 7–12):
- **P3, gộp tài khoản**: `bsat_order_party` phải theo `merged_into_account_id` để lấy khách của tài khoản đích.
- **P4, SKU đổi mã**: kiểm tra `bv_sat_product_resolved` trả đúng `product_key` cho SKU cũ.
- **P1/P5/P6, nạp trùng, restate, file `_v2`**: dedup "mới nhất theo `(order_hk, line_no)`" ở bridge sẽ xử lý được, cần xác nhận khi tới ngày.
