#!/usr/bin/env python3
"""Tự chấm lab Data Vault. Chạy từ thư mục aw_vault/ SAU KHI đã `dbt build` trên target dev (DuckDB).

  python scripts/check.py            # chấm tất cả
  python scripts/check.py F1 P3      # chỉ chấm vài bài
  python scripts/check.py --list     # liệt kê các bài chấm

Kết quả:  ✅ PASS   ❌ FAIL   ⏭️  SKIP (chưa có bảng / chưa tới ngày cần thiết)
Đáp án chuẩn luôn tính trực tiếp từ các schema nguồn (erp, crm, shop, reseller, wms, rma, ref),
không phụ thuộc code của bạn. Contract tên bảng/cột của mart: xem README.md, mục "Contract chấm bài".
"""
import re
import sys
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent.parent
DB_PATH = ROOT / "lab.duckdb"
SOURCE_SCHEMAS = ("erp", "crm", "shop", "reseller", "wms", "rma", "ref", "_lab")
PASS, FAIL, SKIP = "✅ PASS", "❌ FAIL", "⏭️  SKIP"

# ngày bắt đầu của từng sự cố (khớp scripts/simulate.py)
DUP_LOAD_DAY, CRM_RENAME_DAY, ACCOUNT_MERGE_DAY, SKU_RECODE_DAY, FINAL_DAY = 7, 8, 9, 10, 12


class Skip(Exception):
    pass


class Fail(Exception):
    pass


con: duckdb.DuckDBPyConnection
DAY: int


def q(sql, params=None):
    return con.execute(sql, params or []).fetchall()


def q1(sql, params=None):
    return con.execute(sql, params or []).fetchone()[0]


def need_day(n, why):
    if DAY < n:
        raise Skip(f"cần tới ngày {n} ({why}); hiện ở ngày {DAY}")


def columns(schema, table, db="lab"):
    return [r[0].lower() for r in q(
        "select column_name from information_schema.columns where table_catalog = ? and table_schema = ? "
        "and table_name = ? order by ordinal_position", [db, schema, table])]


def user_tables(pattern):
    """Các bảng/view của bạn (ngoài schema nguồn) có tên khớp regex `pattern`."""
    rows = q("select table_schema, table_name from information_schema.tables where table_catalog = 'lab' "
             f"and table_schema not in {SOURCE_SCHEMAS} order by table_schema like '%mart%' desc, table_schema")
    return [(s, t) for s, t in rows if re.fullmatch(pattern, t.lower())]


def find(name):
    hits = user_tables(re.escape(name))
    if not hits:
        raise Skip(f"chưa thấy bảng/view `{name}` (chưa build?)")
    s, t = hits[0]
    return f'lab."{s}"."{t}"', s, t


# =========================================================================== ĐÁP ÁN CHUẨN

def build_truth():
    """Dựng các bảng đáp án trong DB bộ nhớ (schema main), đọc nguồn từ lab.duckdb (chỉ đọc)."""
    crm_email = "email_address" if "email_address" in columns("crm", "customers") else "email"
    merged = "merged_into_account_id" if "merged_into_account_id" in columns("shop", "accounts") else "null::varchar"
    con.execute(f"""
    create or replace table t_dim_customer as
    select customer_code, lower(trim({crm_email})) as email, territory_code,
           _extract_date < (select max(_extract_date) from lab.crm.customers) as is_deleted
    from lab.crm.customers
    qualify row_number() over (partition by customer_code order by _extract_date desc) = 1;

    create or replace table t_dim_product as
    select p.product_key, p.product_sku, p.list_price, p.standard_cost, s.subcategory_name, c.category_name
    from lab.erp.products p
    left join lab.erp.product_subcategories s using (product_subcategory_key)
    left join lab.erp.product_categories c using (product_category_key);

    create or replace table t_dim_reseller as
    select reseller_code, reseller_name, territory_code from lab.reseller.resellers;

    create or replace table t_sku as
    select product_sku as sku, product_key from lab.erp.products
    union select old_sku, product_key from lab.erp.sku_changes;

    create or replace table t_accounts as
    with a as (select web_account_id, crm_customer_code, {merged} as merged_into from lab.shop.accounts)
    select a.web_account_id,
           case when a.merged_into is null then a.crm_customer_code else m.crm_customer_code end as customer_code
    from a left join a m on m.web_account_id = a.merged_into;

    create or replace table t_lines as
    with web_orders as (
        select * from lab.shop.orders
        qualify row_number() over (partition by order_number order by _loaded_at desc, updated_at desc) = 1),
    web_lines as (
        select * from lab.shop.order_lines
        qualify row_number() over (partition by order_number, line_no order by _loaded_at desc) = 1),
    res_lines as (
        select * from lab.reseller.order_lines
        qualify row_number() over (partition by order_ref, line_no order by _loaded_at desc) = 1)
    select l.order_number, l.line_no, 'web' as channel, o.order_ts::date as order_date, a.customer_code,
           null::varchar as reseller_code, t.territory_code, s.product_key, l.quantity, l.unit_price,
           o.currency_code, l.quantity * l.unit_price as amount_local, o.status = 'cancelled' as is_cancelled
    from web_lines l
    join web_orders o using (order_number)
    left join t_accounts a on a.web_account_id = o.web_account_id
    left join lab.erp.territories t on t.sales_territory_key = o.sales_territory_key
    left join t_sku s on s.sku = l.sku
    union all
    select l.order_ref, l.line_no, 'reseller', l.order_date, null, l.reseller_code, h.territory_code, s.product_key,
           l.quantity, l.unit_price, l.currency_code, l.quantity * l.unit_price, false
    from res_lines l
    left join lab._lab.reseller_territory_history h
           on h.reseller_code = l.reseller_code and l.order_date between h.valid_from and h.valid_to
    left join t_sku s on s.sku = l.sku;

    create or replace table t_fct_order_lines as
    select x.*,
           round(x.amount_local / case when x.currency_code = 'USD' then 1 else f.units_per_usd end, 2) as amount_usd
    from t_lines x
    asof left join lab.ref.fx_rates f on f.quote_currency = x.currency_code and x.order_date >= f.rate_date;

    create or replace table t_fct_daily_revenue as
    select order_date, channel, territory_code, count(distinct order_number) as order_count,
           sum(quantity) as quantity, round(sum(amount_usd), 2) as revenue_usd
    from t_fct_order_lines where not is_cancelled
    group by all;

    create or replace table t_fct_order_fulfillment as
    with orders as (select distinct order_number, channel, order_date from t_fct_order_lines),
    ev as (select distinct event_id, order_ref, event_type, event_ts from lab.wms.shipment_events
           where event_id is not null)
    select o.order_number, o.channel, o.order_date,
           min(case when event_type = 'picked' then event_ts end) as picked_at,
           min(case when event_type = 'shipped' then event_ts end) as shipped_at,
           min(case when event_type = 'delivered' then event_ts end) as delivered_at
    from orders o left join ev on ev.order_ref = o.order_number
    group by all;

    create or replace table t_fct_returns as
    with t as (select r.*, s.product_key,
               upper(md5(nullif(upper(trim(cast(r.order_number as varchar))), ''))) as order_hk,
               upper(md5(nullif(upper(trim(cast(r.sku as varchar))), ''))) as product_hk
               from lab.rma.return_tickets r left join t_sku s using (sku))
    select t.ticket_id, t.order_hk, t.product_hk, t.quantity, t.status,
           case when t.status = 'refunded' then round(t.refund_amount /
                case when t.currency_code = 'USD' then 1 else f.units_per_usd end, 2) end as refund_amount_usd
    from (select *, updated_at::date as refund_date from t) t
    asof left join lab.ref.fx_rates f on f.quote_currency = t.currency_code and t.refund_date >= f.rate_date;
    """)


# =========================================================================== SO SÁNH

def expr(col, kind, side):
    c = f'{side}."{col}"'
    return {"num": f"cast({c} as double)", "int": f"cast({c} as bigint)", "date": f"cast({c} as date)",
            "ts": f"cast({c} as timestamp)", "bool": f"cast({c} as boolean)", "str": f"cast({c} as varchar)"}[kind]


def compare(truth, user_rel, schema, table, keys, cols, where_truth="true", label=None):
    """keys: [(col, kind)], cols: [(col, kind, tol)]. Trả về số dòng đã so khớp."""
    have = columns(schema, table)
    missing = [c for c, *_ in keys + cols if c not in have]
    if missing:
        raise Fail(f"{table} thiếu cột {missing} (đang có: {have})")
    kexpr_u = ", ".join(expr(k, t, "u") for k, t in keys)
    dups = q1(f"select count(*) from (select {kexpr_u} from {user_rel} u group by all having count(*) > 1)")
    if dups:
        ex = q(f"select {kexpr_u}, count(*) from {user_rel} u group by all having count(*) > 1 limit 3")
        raise Fail(f"{table}: {dups} khoá bị trùng theo {[k for k, _ in keys]}, ví dụ {ex}")
    on = " and ".join(f"{expr(k, t, 't')} = {expr(k, t, 'u')}" for k, t in keys)
    tsel = f"(select * from {truth} where {where_truth})"
    n_truth = q1(f"select count(*) from {tsel}")
    knames = ", ".join(f't."{k}"' for k, _ in keys)
    miss = q(f"select {knames} from {tsel} t anti join {user_rel} u on {on} limit 3")
    n_miss = q1(f"select count(*) from {tsel} t anti join {user_rel} u on {on}")
    if n_miss:
        raise Fail(f"{label or table}: thiếu {n_miss}/{n_truth} dòng, ví dụ {miss}")
    if where_truth == "true":
        n_extra = q1(f"select count(*) from {user_rel} u anti join {truth} t on {on}")
        if n_extra:
            ex = q(f"select {kexpr_u} from {user_rel} u anti join {truth} t on {on} limit 3")
            raise Fail(f"{table}: thừa {n_extra} dòng không có trong đáp án, ví dụ {ex}")
    for col, kind, tol in cols:
        a, b = expr(col, kind, "t"), expr(col, kind, "u")
        cond = (f"({a} is null) <> ({b} is null) or abs({a} - {b}) > {tol}" if kind == "num"
                else f"{a} is distinct from {b}")
        n_bad = q1(f"select count(*) from {tsel} t join {user_rel} u on {on} where {cond}")
        if n_bad:
            ex = q(f"select {knames}, {a} as dap_an, {b} as cua_ban from {tsel} t join {user_rel} u on {on} "
                   f"where {cond} limit 3")
            raise Fail(f"{label or table}.{col}: sai {n_bad}/{n_truth} dòng, ví dụ (khoá..., đáp án, của bạn) {ex}")
    return n_truth


FCT_KEYS = [("order_number", "str"), ("line_no", "int")]
FCT_COLS = [("channel", "str", 0), ("order_date", "date", 0), ("customer_code", "str", 0),
            ("reseller_code", "str", 0), ("territory_code", "str", 0), ("product_key", "int", 0),
            ("quantity", "int", 0), ("unit_price", "num", 0.005), ("currency_code", "str", 0),
            ("amount_local", "num", 0.005), ("amount_usd", "num", 0.011), ("is_cancelled", "bool", 0)]


def fct_subset(where, label):
    rel, s, t = find("fct_order_lines")
    n = compare("t_fct_order_lines", rel, s, t, FCT_KEYS, FCT_COLS, where_truth=where, label=label)
    if n == 0:
        raise Fail(f"{label}: đáp án rỗng (kịch bản không như dự kiến?)")
    return f"{n} dòng đúng"


# =========================================================================== BÀI CHẤM

def d1():
    """dim_customer: 1 dòng / customer_code từng xuất hiện trong CRM; email chuẩn hoá, territory hiện tại, is_deleted"""
    rel, s, t = find("dim_customer")
    n = compare("t_dim_customer", rel, s, t, [("customer_code", "str")],
                [("email", "str", 0), ("territory_code", "str", 0), ("is_deleted", "bool", 0)])
    return f"{n} khách"


def d2():
    """dim_product: 1 dòng / product_key; SKU, giá niêm yết, giá vốn hiện tại; tên subcategory, category"""
    rel, s, t = find("dim_product")
    n = compare("t_dim_product", rel, s, t, [("product_key", "int")],
                [("product_sku", "str", 0), ("list_price", "num", 0.00005), ("standard_cost", "num", 0.00005),
                 ("subcategory_name", "str", 0), ("category_name", "str", 0)])
    return f"{n} sản phẩm"


def d3():
    """dim_reseller: 1 dòng / đại lý, territory hiện tại"""
    rel, s, t = find("dim_reseller")
    n = compare("t_dim_reseller", rel, s, t, [("reseller_code", "str")],
                [("reseller_name", "str", 0), ("territory_code", "str", 0)])
    return f"{n} đại lý"


def f1():
    """fct_order_lines: 1 dòng / dòng đơn của CẢ 2 kênh (web + reseller), tiền địa phương và USD"""
    rel, s, t = find("fct_order_lines")
    n = compare("t_fct_order_lines", rel, s, t, FCT_KEYS, FCT_COLS)
    return f"{n} dòng đơn"


def f2():
    """fct_daily_revenue: ngày × kênh × territory, bỏ đơn huỷ, revenue_usd = tổng amount_usd của các dòng"""
    rel, s, t = find("fct_daily_revenue")
    n = compare("t_fct_daily_revenue", rel, s, t,
                [("order_date", "date"), ("channel", "str"), ("territory_code", "str")],
                [("order_count", "int", 0), ("quantity", "int", 0), ("revenue_usd", "num", 0.05)])
    return f"{n} ô ngày × kênh × territory"


def f3():
    """fct_order_fulfillment: accumulating snapshot 1 dòng / đơn, mốc picked/shipped/delivered đầu tiên"""
    rel, s, t = find("fct_order_fulfillment")
    n = compare("t_fct_order_fulfillment", rel, s, t, [("order_number", "str")],
                [("channel", "str", 0), ("order_date", "date", 0), ("picked_at", "ts", 0),
                 ("shipped_at", "ts", 0), ("delivered_at", "ts", 0)])
    return f"{n} đơn"


def f4():
    """fct_returns: 1 dòng / ticket, trạng thái hiện tại, order_hk, product_hk, tiền hoàn quy USD theo ngày hoàn"""
    rel, s, t = find("fct_returns")
    n = compare("t_fct_returns", rel, s, t, [("ticket_id", "str")],
                [("order_hk", "str", 0), ("product_hk", "str", 0), ("quantity", "int", 0),
                 ("status", "str", 0), ("refund_amount_usd", "num", 0.011)])
    return f"{n} ticket"


def _dv_tables(prefix_re):
    hits = user_tables(prefix_re)
    if not hits:
        raise Skip(f"chưa thấy bảng nào tên khớp `{prefix_re}`")
    return hits


def _hash_col(cols):
    for c in cols:
        if c.endswith("_hk") or c.endswith("_pk"):
            return c
    return None


def _ldts_col(cols):
    for c in ("load_datetime", "load_ts", "ldts", "load_date", "dv_load_ts", "load_dts"):
        if c in cols:
            return c
    return None


def v1():
    """Raw vault — hub_*: hash key không NULL, không trùng"""
    bad, ok = [], 0
    for s, t in _dv_tables(r"hub_.+"):
        cols = columns(s, t)
        hk = _hash_col(cols)
        if not hk:
            bad.append(f"{s}.{t}: không thấy cột hash key (*_hk hoặc *_pk)")
            continue
        n_null = q1(f'select count(*) from lab."{s}"."{t}" where "{hk}" is null')
        n_dup = q1(f'select count(*) from (select "{hk}" from lab."{s}"."{t}" group by 1 having count(*) > 1)')
        if n_null or n_dup:
            bad.append(f"{s}.{t}: {n_null} hash key NULL, {n_dup} hash key trùng")
        ok += 1
    if bad:
        raise Fail("; ".join(bad))
    return f"{ok} hub"


def v2():
    """Raw vault — link_*: hash key của link không trùng"""
    bad, ok = [], 0
    for s, t in _dv_tables(r"(link|lnk|nh_link|t_link)_.+"):
        hk = _hash_col(columns(s, t))
        if not hk:
            bad.append(f"{s}.{t}: không thấy cột hash key (*_hk hoặc *_pk)")
            continue
        n_dup = q1(f'select count(*) from (select "{hk}" from lab."{s}"."{t}" group by 1 having count(*) > 1)')
        if n_dup and not t.lower().startswith(("nh_link", "t_link")):
            bad.append(f"{s}.{t}: {n_dup} hash key trùng")
        ok += 1
    if bad:
        raise Fail("; ".join(bad))
    return f"{ok} link"


def v3():
    """Raw vault — sat_* / eff_sat_*: không trùng (hash key, load time); không có 2 phiên bản liền nhau giống hệt hashdiff"""
    bad, ok = [], 0
    for s, t in _dv_tables(r"(sat|eff_sat|esat)_.+"):
        cols = columns(s, t)
        hk, ld = _hash_col(cols), _ldts_col(cols)
        if not hk or not ld:
            bad.append(f"{s}.{t}: cần cột hash key (*_hk/*_pk) và cột thời điểm nạp (load_datetime/load_ts/ldts)")
            continue
        rel = f'lab."{s}"."{t}"'
        n_dup = q1(f'select count(*) from (select "{hk}", "{ld}" from {rel} group by all having count(*) > 1)')
        if n_dup:
            bad.append(f"{s}.{t}: {n_dup} cặp (hash key, {ld}) trùng")
        hd = next((c for c in cols if "hashdiff" in c), None)
        if hd and not t.lower().startswith(("eff_sat", "esat")):
            n_same = q1(f"""select count(*) from (select "{hd}" = lag("{hd}") over (partition by "{hk}" order by "{ld}")
                            as same from {rel}) where same""")
            if n_same:
                bad.append(f"{s}.{t}: {n_same} phiên bản liền nhau trùng {hd} (satellite phải chỉ thêm khi có thay đổi)")
        ok += 1
    if bad:
        raise Fail("; ".join(bad))
    return f"{ok} satellite"


def p1():
    """Sự cố P1 (ngày 7): đơn bị nạp 2 lần không được nhân đôi trong fct_order_lines"""
    need_day(DUP_LOAD_DAY, "sự cố P1")
    return fct_subset("""order_number in (select order_number from lab.shop.orders group by 1 having count(*) > 1)""",
                      "P1 fct_order_lines (đơn bị nạp trùng)")


def p2():
    """Sự cố P2 (ngày 8): sau khi CRM đổi tên cột, dim_customer vẫn có email cho mọi khách"""
    need_day(CRM_RENAME_DAY, "sự cố P2")
    rel, s, t = find("dim_customer")
    n = compare("t_dim_customer", rel, s, t, [("customer_code", "str")], [("email", "str", 0)],
                where_truth="not is_deleted", label="P2 dim_customer")
    return f"{n} khách có email đúng"


def p3():
    """Sự cố P3 (ngày 9): đơn của tài khoản alias đã gộp quy về đúng customer_code"""
    need_day(ACCOUNT_MERGE_DAY, "sự cố P3")
    return fct_subset("""channel = 'web' and order_number in (select o.order_number from lab.shop.orders o
                         join lab.shop.accounts a using (web_account_id) where a.account_status = 'merged')""",
                      "P3 fct_order_lines (tài khoản đã gộp)")


def p4():
    """Sự cố P4 (ngày 10): SKU đổi mã vẫn ra cùng product_key ở fct_order_lines, dim_product, fct_returns"""
    need_day(SKU_RECODE_DAY, "sự cố P4")
    msg = fct_subset("""product_key in (select product_key from lab.erp.sku_changes)""",
                     "P4 fct_order_lines (sản phẩm đổi SKU)")
    rel, s, t = find("dim_product")
    n = q1(f'select count(*) from {rel} where product_key in (select product_key from lab.erp.sku_changes)')
    if n != q1("select count(distinct product_key) from lab.erp.sku_changes"):
        raise Fail(f"dim_product có {n} dòng cho các sản phẩm đổi SKU (cần đúng 1 dòng / product_key)")
    rel, s, t = find("fct_returns")
    compare("t_fct_returns", rel, s, t, [("ticket_id", "str")], [("product_hk", "str", 0)],
            where_truth="product_hk in (select upper(md5(nullif(upper(trim(cast(product_sku as varchar))), ''))) from lab.erp.products where product_key in (select product_key from lab.erp.sku_changes))",
            label="P4 fct_returns")
    return msg


def p5():
    """Sự cố P5 (ngày 11, restate ngày 12): dòng đơn GB ngày 11/12 phải lấy bản restate đúng giá"""
    need_day(FINAL_DAY, "bản restate của sự cố P5 về ngày 12")
    return fct_subset("""order_number in (select order_number from lab.shop.order_lines group by 1
                         having count(distinct _loaded_at) > 1)""", "P5 fct_order_lines (dòng GB được restate)")


def p6():
    """Sự cố P6 (ngày 12): sự kiện kho gửi lại / event_id NULL không làm sai fulfillment; file đại lý v2 được dùng"""
    need_day(FINAL_DAY, "sự cố P6")
    rel, s, t = find("fct_order_fulfillment")
    n = compare("t_fct_order_fulfillment", rel, s, t, [("order_number", "str")],
                [("picked_at", "ts", 0), ("shipped_at", "ts", 0), ("delivered_at", "ts", 0)],
                where_truth="""order_number in (select order_ref from lab.wms.shipment_events
                               where event_id is null or event_id in (select event_id from lab.wms.shipment_events
                               group by 1 having count(*) > 1))""", label="P6 fct_order_fulfillment")
    msg = fct_subset("""order_number in (select order_ref from lab.reseller.order_lines where _file_name like '%_v2.csv')""",
                     "P6 fct_order_lines (file đại lý v2)")
    return f"{n} đơn có sự kiện trùng/lỗi đúng; {msg}"


CHECKS = [("D1", d1), ("D2", d2), ("D3", d3), ("F1", f1), ("F2", f2), ("F3", f3), ("F4", f4),
          ("V1", v1), ("V2", v2), ("V3", v3),
          ("P1", p1), ("P2", p2), ("P3", p3), ("P4", p4), ("P5", p5), ("P6", p6)]


def main(argv):
    global con, DAY
    if "--list" in argv:
        for cid, fn in CHECKS:
            print(f"{cid}  {fn.__doc__}")
        return 0
    if not DB_PATH.exists():
        sys.exit("Chưa có lab.duckdb. Chạy: python scripts/simulate.py reset")
    con = duckdb.connect()
    try:
        con.execute(f"attach '{DB_PATH.as_posix()}' as lab (read_only)")
    except duckdb.IOException as e:
        sys.exit(f"Không mở được {DB_PATH}: {e}\n→ Đóng tiến trình đang giữ file (DBeaver, dbt...) rồi thử lại.")
    DAY = q1("select day from lab._lab.state")
    build_truth()
    wanted = {a.upper() for a in argv[1:]}
    print(f"Chấm ở NGÀY {DAY}\n")
    counts = {PASS: 0, FAIL: 0, SKIP: 0}
    for cid, fn in CHECKS:
        if wanted and cid not in wanted:
            continue
        try:
            res, msg = PASS, fn()
        except Skip as e:
            res, msg = SKIP, str(e)
        except Fail as e:
            res, msg = FAIL, str(e)
        except duckdb.Error as e:
            res, msg = FAIL, f"lỗi SQL khi chấm: {e}".splitlines()[0]
        counts[res] += 1
        print(f"{res}  {cid}  {fn.__doc__}\n        → {msg}")
    print(f"\nTổng: {counts[PASS]} PASS · {counts[FAIL]} FAIL · {counts[SKIP]} SKIP")
    return 1 if counts[FAIL] else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
