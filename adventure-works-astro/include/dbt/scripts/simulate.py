#!/usr/bin/env python3
"""Giả lập 7 hệ thống nguồn của AdventureWorks Cycles thay đổi theo từng NGÀY (lab Data Vault).

Chạy từ thư mục aw_vault/:
  python scripts/simulate.py reset            # XOÁ toàn bộ lab.duckdb (cả model dbt), nạp dữ liệu ngày 0
  python scripts/simulate.py next             # sang ngày kế tiếp (1 → 12)
  python scripts/simulate.py status           # đang ở ngày nào, đã xảy ra những gì
  python scripts/simulate.py status --reveal  # hiện cả chi tiết sự cố (ngày 7–12), chỉ xem khi bí
  python scripts/simulate.py goto N           # reset rồi nhảy thẳng tới ngày N
                                              # (cảnh báo: raw vault sẽ không thấy trạng thái các ngày ở giữa)

Dữ liệu gốc đọc từ ../data/*.csv (AdventureWorks). Mọi thứ còn lại sinh TẤT ĐỊNH từ SEED.
Ngày N có ngày nghiệp vụ 2021-11-30 + N. Connector nạp dữ liệu của ngày nghiệp vụ d lúc 06:00 sáng d+1.
Ngày 0 có sẵn lịch sử 01/01 → 30/11/2021. Ngày 1–6: giai đoạn xây dựng (kịch bản công khai trong README).
Ngày 7–12: sự cố production (chi tiết bị giấu).

Schema _lab chỉ dùng để điều khiển giả lập và chấm bài: đừng đọc nó trong model.
"""
import csv
import random
import sys
from collections import Counter, defaultdict
from datetime import date, datetime, time, timedelta
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent.parent          # aw_vault/
DATA_DIR = ROOT.parent / "data"                         # dữ liệu gốc AdventureWorks
DB_PATH = ROOT / "lab.duckdb"
CACHE = ROOT / ".sim_cache"

D0 = date(2021, 11, 30)              # ngày nghiệp vụ của ngày 0
HISTORY_START = date(2021, 1, 1)
MAX_DAY = 12
STABLE_DAY = 6                       # từ sau ngày này là giai đoạn sự cố
SEED = 2021

SOURCE_SCHEMAS = ["erp", "crm", "shop", "reseller", "wms", "rma", "ref", "_lab"]


def bdate(day: int) -> date:
    return D0 + timedelta(days=day)


def load_of(d: date) -> datetime:
    """Thời điểm connector nạp dữ liệu phát sinh ngày nghiệp vụ d (06:00 sáng hôm sau)."""
    return datetime.combine(d + timedelta(days=1), time(6, 0))


def load_ts(day: int) -> datetime:
    return load_of(bdate(day))


def lab_now(day: int) -> datetime:
    return load_ts(day) + timedelta(minutes=30)


def at(d: date, hh: int, mm: int = 0) -> datetime:
    return datetime.combine(d, time(hh, mm))


def money(x) -> Decimal:
    return Decimal(x).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def read_csv(name: str):
    with open(DATA_DIR / f"{name}.csv", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def daterange(a: date, b: date):
    d = a
    while d <= b:
        yield d
        d += timedelta(days=1)


# =========================================================================== THAM SỐ KỊCH BẢN

TERRITORY_META = {  # sales_territory_key: (territory_code, currency)
    1: ("US-NW", "USD"), 2: ("US-NE", "USD"), 3: ("US-C", "USD"), 4: ("US-SW", "USD"), 5: ("US-SE", "USD"),
    6: ("CA", "CAD"), 7: ("FR", "EUR"), 8: ("DE", "EUR"), 9: ("AU", "AUD"), 10: ("GB", "GBP"),
}
CODE_TO_TKEY = {code: k for k, (code, _) in TERRITORY_META.items()}
COUNTRY_CODE = {"United States": "US", "Canada": "CA", "France": "FR", "Germany": "DE",
                "Australia": "AU", "United Kingdom": "GB"}
WAREHOUSE = {"North America": "WH-NA", "Europe": "WH-EU", "Pacific": "WH-PAC"}
TRANSIT_DAYS = {"North America": (2, 4), "Europe": (3, 5), "Pacific": (4, 7)}
CARRIER = {"US": "UPS", "CA": "Canada Post", "FR": "DHL", "DE": "DHL", "GB": "Royal Mail", "AU": "AusPost"}
FX_BASE = {"CAD": 1.2500, "EUR": 0.8500, "GBP": 0.7300, "AUD": 1.3300}   # số đơn vị tiền / 1 USD

CITIES = {  # territory_code: [(city, state_province, postal_code)]
    "US-NW": [("Seattle", "WA", "98101"), ("Portland", "OR", "97201"), ("Boise", "ID", "83702")],
    "US-NE": [("New York", "NY", "10001"), ("Boston", "MA", "02108"), ("Philadelphia", "PA", "19103")],
    "US-C": [("Chicago", "IL", "60601"), ("Columbus", "OH", "43215"), ("Detroit", "MI", "48201")],
    "US-SW": [("Los Angeles", "CA", "90012"), ("Phoenix", "AZ", "85004"), ("Dallas", "TX", "75201")],
    "US-SE": [("Miami", "FL", "33130"), ("Atlanta", "GA", "30303"), ("Charlotte", "NC", "28202")],
    "CA": [("Vancouver", "BC", "V6B 1A1"), ("Toronto", "ON", "M5H 2N2"), ("Calgary", "AB", "T2P 1J9")],
    "FR": [("Paris", "75", "75001"), ("Lyon", "69", "69001"), ("Bordeaux", "33", "33000")],
    "DE": [("Berlin", "BE", "10115"), ("Hamburg", "HH", "20095"), ("Munich", "BY", "80331")],
    "AU": [("Sydney", "NSW", "2000"), ("Melbourne", "VIC", "3000"), ("Brisbane", "QLD", "4000")],
    "GB": [("London", "ENG", "EC1A 1BB"), ("Manchester", "ENG", "M1 1AE"), ("Bristol", "ENG", "BS1 4DJ")],
}
STREETS = ["Main St", "Oak Ave", "Park Rd", "Lake View", "Hill St", "River Rd", "Station Rd", "Market St",
           "High St", "Elm St", "Church Ln", "Bridge Rd"]
OCCUPATIONS = ["Professional", "Management", "Skilled Manual", "Clerical", "Manual"]
PAYMENTS = [("card", 60), ("paypal", 30), ("bank_transfer", 10)]
RETURN_REASONS = [("damaged", 30), ("wrong_size", 30), ("not_as_described", 20), ("changed_mind", 20)]
RESELLER_TYPES = [("Specialty Bike Shop", 60, (0.10, 0.15), 0.40),   # (loại, tỷ trọng, chiết khấu, xác suất đặt/tuần)
                  ("Value Added Reseller", 30, (0.15, 0.25), 0.45),
                  ("Warehouse", 10, (0.25, 0.35), 0.60)]
RESELLER_WEIGHTS = {"US-NW": 8, "US-NE": 6, "US-C": 6, "US-SW": 9, "US-SE": 6,
                    "CA": 5, "FR": 5, "DE": 5, "AU": 5, "GB": 5}
RESELLER_WORDS = (["Pedal", "Spoke", "Summit", "Velo", "Trail", "Gear", "Chain", "Crank", "Peak", "Wheel"],
                  ["Cycles", "Bike Shop", "Outfitters", "Sports", "Bikes & More", "Cycle Works"])

NEW_PRODUCT_DAY = 3        # ERP thêm sản phẩm mới
NEW_PRODUCT_KEY = 607
NEW_PRODUCT_FROM = 214     # nhân bản từ Sport-100 Helmet, Red
PRICE_CHANGE_DAY = 1       # 3 mẫu xe bán chạy giảm giá 10%
COST_CHANGE_DAY = 5        # 8 phụ kiện tăng giá vốn 6%
MOVE_DAY = 3               # 1 khách chuyển từ FR sang DE
GDPR_DAY = 4               # 1 khách yêu cầu xoá dữ liệu
RESELLER_FILE_DAY = 6      # thứ Hai 06/12: file đại lý của tuần 29/11 → 05/12
DUP_LOAD_DAY = 7           # P1
CRM_RENAME_DAY = 8         # P2
ACCOUNT_MERGE_DAY = 9      # P3
SKU_RECODE_DAY = 10        # P4
GBP_BUG_DAY = 11           # P5
FINAL_DAY = 12             # P6 + restate


# =========================================================================== NHẬT KÝ KỊCH BẢN

PUBLIC_NOTES = {
    0: "Nạp ban đầu: lịch sử 01/01 → 30/11/2021 của 7 nguồn (erp, crm, shop, reseller, wms, rma, ref)",
    1: "ERP giảm giá niêm yết 10% cho 3 mẫu xe bán chạy. CRM cập nhật vài thuộc tính khách",
    2: "CRM: 3 khách thêm địa chỉ giao hàng (shipping), 2 khách đổi email. WMS có vài sự kiện về trễ",
    3: "ERP ra sản phẩm mới (Sport-100 Helmet, Green). 1 khách chuyển nhà từ Pháp sang Đức (CRM đổi territory + địa chỉ)",
    4: "Thứ Bảy (không có tỷ giá). 1 khách yêu cầu xoá dữ liệu (GDPR): CRM xoá cứng, shop đóng tài khoản và xoá email",
    5: "Chủ Nhật (không có tỷ giá). ERP tăng giá vốn (standard_cost) 6% cho 8 phụ kiện",
    6: "Thứ Hai: file đại lý tuần 29/11 → 05/12 về. Có 1 đại lý mới và 1 đại lý chuyển territory (hiệu lực từ 01/12)",
}
NORMAL_NOTE = "Ngày vận hành bình thường: đơn mới, trạng thái đơn, sự kiện kho, ticket trả hàng, thay đổi CRM"


# =========================================================================== THẾ GIỚI "SỰ THẬT"

class World:
    """Toàn bộ dòng thời gian của 7 nguồn, sinh tất định. Mỗi bảng nguồn ở ngày N là một hàm thuần của World."""

    def __init__(self):
        self.notes = defaultdict(list)        # day -> [(message, hidden)]
        self._load_reference()
        self._build_fx(random.Random(SEED + 1))
        self._build_products()
        self._build_customers(random.Random(SEED + 2))
        self._build_shop(random.Random(SEED + 3))
        self._build_resellers(random.Random(SEED + 4))
        self._build_wms(random.Random(SEED + 5))
        self._build_rma(random.Random(SEED + 6))
        self._build_notes()

    # ------------------------------------------------------------------ tham chiếu
    def _load_reference(self):
        self.territories = {}
        for r in read_csv("territories"):
            k = int(r["sales_territory_key"])
            code, cur = TERRITORY_META[k]
            self.territories[k] = {"key": k, "code": code, "currency": cur, "region": r["region"],
                                   "country": r["country"], "country_code": COUNTRY_CODE[r["country"]],
                                   "continent": r["continent"]}
        self.categories = [(int(r["product_category_key"]), r["category_name"]) for r in read_csv("product_categories")]
        self.subcategories = [(int(r["product_subcategory_key"]), r["subcategory_name"], int(r["product_category_key"]))
                              for r in read_csv("product_subcategories")]
        self.subcat_to_cat = {s: c for s, _, c in self.subcategories}
        self.calendar = [date.fromisoformat(r["date"]) for r in read_csv("calendar")]
        self.sales = read_csv("sales")
        self.returns_src = read_csv("returns")

    def terr_by_code(self, code):
        return self.territories[CODE_TO_TKEY[code]]

    # ------------------------------------------------------------------ tỷ giá (chỉ ngày làm việc)
    def _build_fx(self, rng):
        self.fx = {}                     # (currency, date) -> Decimal units_per_usd
        for cur, base in FX_BASE.items():
            r = base
            for d in daterange(date(2020, 12, 21), bdate(MAX_DAY)):
                r *= 1 + rng.uniform(-0.003, 0.003)
                if d.weekday() < 5:
                    self.fx[(cur, d)] = Decimal(str(round(r, 6)))

    def rate(self, cur, d):
        """Tỷ giá áp dụng cho ngày d: tỷ giá của ngày làm việc gần nhất <= d."""
        if cur == "USD":
            return Decimal(1)
        k = d
        while (cur, k) not in self.fx:
            k -= timedelta(days=1)
        return self.fx[(cur, k)]

    # ------------------------------------------------------------------ ERP: sản phẩm
    def _build_products(self):
        self.products = {}
        for r in read_csv("products"):
            k = int(r["product_key"])
            self.products[k] = {
                "product_key": k, "sku": r["product_sku"], "name": r["product_name"], "model": r["model_name"],
                "description": r["product_description"], "color": r["product_color"] or None,
                "size": r["product_size"], "style": r["product_style"], "subcat": int(r["product_subcategory_key"]),
                "cost": Decimal(r["product_cost"]), "price": Decimal(r["product_price"]), "launch_day": None,
            }
        base = self.products[NEW_PRODUCT_FROM]
        self.products[NEW_PRODUCT_KEY] = {**base, "product_key": NEW_PRODUCT_KEY, "sku": base["sku"][:-2] + "-G",
                                          "name": base["name"].rsplit(",", 1)[0] + ", Green", "color": "Green",
                                          "launch_day": NEW_PRODUCT_DAY}
        skus = [p["sku"] for p in self.products.values()]
        assert len(skus) == len(set(skus)), "SKU trong ERP phải duy nhất"

        line_count = Counter(int(s["product_key"]) for s in self.sales)
        self.sold_products = sorted(line_count)

        def cat(k):
            return self.subcat_to_cat[self.products[k]["subcat"]]

        bikes = sorted((k for k in line_count if cat(k) == 1), key=lambda k: (-line_count[k], k))
        accessories = sorted((k for k in line_count if cat(k) == 4 and k != NEW_PRODUCT_FROM),
                             key=lambda k: (-line_count[k], k))
        # (ngày lab, product_key, cột, giá trị mới)
        self.product_changes = []
        for k in bikes[:3]:
            self.product_changes.append((PRICE_CHANGE_DAY, k, "price", money(self.products[k]["price"] * Decimal("0.9"))))
        for k in sorted(accessories)[:8]:
            self.product_changes.append((COST_CHANGE_DAY, k, "cost", (self.products[k]["cost"] * Decimal("1.06"))
                                         .quantize(Decimal("0.0001"), rounding=ROUND_HALF_UP)))
        self.sku_recodes = []            # (old_sku, new_sku, product_key, effective_date)
        for k in accessories[:2]:
            old = self.products[k]["sku"]
            self.sku_recodes.append((old, f"{old}-R2", k, bdate(SKU_RECODE_DAY)))
            self.product_changes.append((SKU_RECODE_DAY, k, "sku", f"{old}-R2"))
        self.price_cut_products = bikes[:3]
        self.recoded_products = [k for _, _, k, _ in self.sku_recodes]

    def product_attr(self, k, field, d: date):
        """Giá trị của cột `field` hiệu lực vào ngày nghiệp vụ d."""
        v = self.products[k][field]
        for day, pk, f, val in self.product_changes:
            if pk == k and f == field and bdate(day) <= d:
                v = val
        return v

    def product_state(self, k, day):
        p = self.products[k]
        if p["launch_day"] is not None and p["launch_day"] > day:
            return None
        row = dict(p)
        upd = at(bdate(p["launch_day"]), 8) if p["launch_day"] is not None else at(date(2020, 6, 1), 8)
        for d, pk, f, val in self.product_changes:
            if pk == k and d <= day:
                row[f] = val
                upd = at(bdate(d), 8)
        row["updated_at"] = upd
        row["_loaded_at"] = load_of(upd.date())
        return row

    # ------------------------------------------------------------------ CRM: khách hàng + địa chỉ
    def _build_customers(self, rng):
        orders_by_cust = defaultdict(list)
        for s in self.sales:
            orders_by_cust[int(s["customer_key"])].append((s["order_date"], s["order_number"], int(s["territory_key"])))
        terr_weights = Counter(int(s["territory_key"]) for s in self.sales)
        tkeys = sorted(terr_weights)
        self.customers = {}
        for r in read_csv("customers"):
            k = int(r["customer_key"])
            orders = sorted(orders_by_cust.get(k, []))
            if orders:
                first = date.fromisoformat(orders[0][0])
                tkey = orders[0][2]
                created = first if rng.random() < 0.25 else first - timedelta(days=rng.randint(1, 300))
            else:
                first = None
                tkey = rng.choices(tkeys, weights=[terr_weights[t] for t in tkeys])[0]
                span = (bdate(MAX_DAY) - date(2019, 6, 1)).days
                created = date(2019, 6, 1) + timedelta(days=rng.randint(0, span))
            created_at = datetime.combine(created, time(rng.randint(7, 22), rng.randint(0, 59)))
            email = r["email_address"]
            crm_email = email
            if rng.random() < 0.03:                 # nhập tay: viết hoa chữ đầu, dính khoảng trắng
                crm_email = email[0].upper() + email[1:] + " "
            upd = created_at
            if created < D0 - timedelta(days=30) and rng.random() < 0.4:
                upd = created_at + timedelta(days=rng.randint(1, (D0 - created).days - 1), hours=rng.randint(0, 5))
            terr = self.territories[tkey]
            city, state, postal = rng.choice(CITIES[terr["code"]])
            addresses = {"home": (f"{rng.randint(1, 9999)} {rng.choice(STREETS)}", city, state, postal, terr["country_code"])}
            if rng.random() < 0.30:
                c2, s2, p2 = rng.choice(CITIES[terr["code"]])
                addresses["shipping"] = (f"{rng.randint(1, 9999)} {rng.choice(STREETS)}", c2, s2, p2, terr["country_code"])
            if rng.random() < 0.10:
                c3, s3, p3 = rng.choice(CITIES[terr["code"]])
                addresses["billing"] = (f"PO Box {rng.randint(100, 9999)}", c3, s3, p3, terr["country_code"])
            self.customers[k] = {
                "key": k, "code": f"AW{k:08d}", "title": r["prefix"] or None, "first_name": r["first_name"],
                "last_name": r["last_name"], "birth_date": r["birth_date"], "marital_status": r["marital_status"],
                "gender": r["gender"] or None, "email": crm_email, "shop_email": email.lower(),
                "annual_income": Decimal(r["annual_income"]), "total_children": int(r["total_children"]),
                "education_level": r["education_level"], "occupation": r["occupation"], "home_owner": r["home_owner"],
                "territory_code": terr["code"], "created_at": created_at, "updated_at": upd,
                "first_order": first, "orders": orders, "addresses": addresses,
            }

        # ---- sự kiện có chủ đích
        self.cust_changes = defaultdict(list)   # key -> [(day, ts, {field: value})]
        self.addr_changes = defaultdict(list)   # key -> [(day, type, value | None)]
        lab_window = (bdate(MOVE_DAY + 1).isoformat(), bdate(MAX_DAY).isoformat())
        fr = [c for c in self.customers.values() if c["territory_code"] == "FR" and c["first_order"]
              and c["first_order"] < D0 and any(lab_window[0] <= o[0] <= lab_window[1] for o in c["orders"])]
        self.mover = sorted(fr, key=lambda c: c["key"])[0]["key"]
        city, state, postal = CITIES["DE"][0]
        self.cust_changes[self.mover].append((MOVE_DAY, at(bdate(MOVE_DAY), 11), {"territory_code": "DE"}))
        self.addr_changes[self.mover].append((MOVE_DAY, "home", ("12 Torstrasse", city, state, postal, "DE")))
        if "shipping" in self.customers[self.mover]["addresses"]:
            self.addr_changes[self.mover].append((MOVE_DAY, "shipping", None))

        hist_only = [c for c in self.customers.values() if c["first_order"] and c["orders"][-1][0] < "2021-10-01"]
        self.gdpr = sorted(hist_only, key=lambda c: c["key"])[7]["key"]

        visible_d0 = sorted(k for k, c in self.customers.items()
                            if c["created_at"].date() < D0 - timedelta(days=1) and k not in (self.mover, self.gdpr))
        no_ship = [k for k in visible_d0 if "shipping" not in self.customers[k]["addresses"]]
        for k in rng.sample(no_ship, 3):
            terr = self.customers[k]["territory_code"]
            c2, s2, p2 = CITIES[terr][1]
            self.addr_changes[k].append((2, "shipping", (f"{rng.randint(1, 999)} Harbour Rd", c2, s2, p2,
                                                         self.terr_by_code(terr)["country_code"])))
        for k in rng.sample(visible_d0, 2):
            c = self.customers[k]
            self.cust_changes[k].append((2, at(bdate(2), 14), {"email": f"{c['first_name'].lower()}.{c['last_name'].lower()}{k}@newmail.com"}))
        with_billing = [k for k in visible_d0 if "billing" in self.customers[k]["addresses"]]
        for k in rng.sample(with_billing, 2):
            self.addr_changes[k].append((ACCOUNT_MERGE_DAY, "billing", None))
        for day in range(1, MAX_DAY + 1):       # thay đổi lặt vặt hằng ngày
            for k in rng.sample(visible_d0, 4):
                c = self.customers[k]
                field = rng.choice(["annual_income", "marital_status", "total_children", "home_owner", "occupation"])
                cur = self.customer_attr(k, field, day - 1)
                if field == "annual_income":
                    val = max(Decimal(10000), cur + Decimal(rng.choice([-20000, -10000, 10000, 20000])))
                elif field == "marital_status":
                    val = "S" if cur == "M" else "M"
                elif field == "total_children":
                    val = min(5, cur + 1)
                elif field == "home_owner":
                    val = "N" if cur == "Y" else "Y"
                else:
                    val = rng.choice([o for o in OCCUPATIONS if o != cur])
                self.cust_changes[k].append((day, at(bdate(day), rng.randint(8, 18), rng.randint(0, 59)), {field: val}))

    def customer_attr(self, k, field, day):
        v = self.customers[k][field]
        for d, _, ch in self.cust_changes.get(k, []):
            if d <= day and field in ch:
                v = ch[field]
        return v

    def customer_state(self, k, day):
        """Dòng của khách trong file extract CRM cuối ngày nghiệp vụ bdate(day), hoặc None."""
        c = self.customers[k]
        # khách đăng ký trên web được đồng bộ sang CRM với độ trễ 1 ngày
        if c["created_at"].date() + timedelta(days=1) > bdate(day):
            return None
        if k == self.gdpr and day >= GDPR_DAY:
            return None
        row = {f: c[f] for f in ("code", "title", "first_name", "last_name", "birth_date", "marital_status", "gender",
                                  "email", "annual_income", "total_children", "education_level", "occupation",
                                  "home_owner", "territory_code", "created_at", "updated_at")}
        for d, ts, ch in self.cust_changes.get(k, []):
            if d <= day:
                row.update(ch)
                row["updated_at"] = max(row["updated_at"], ts)
        return row

    def address_state(self, k, day):
        addrs = dict(self.customers[k]["addresses"])
        for d, typ, val in self.addr_changes.get(k, []):
            if d <= day:
                if val is None:
                    addrs.pop(typ, None)
                else:
                    addrs[typ] = val
        return addrs

    # ------------------------------------------------------------------ SHOP: tài khoản, đơn, dòng đơn
    def _build_shop(self, rng):
        orders = {}
        for s in self.sales:
            o = orders.setdefault(s["order_number"], {
                "number": s["order_number"], "date": date.fromisoformat(s["order_date"]),
                "cust": int(s["customer_key"]), "tkey": int(s["territory_key"]), "lines": []})
            o["lines"].append([int(s["order_line_item"]), int(s["product_key"]), int(s["order_quantity"])])
        self.orders = sorted(orders.values(), key=lambda o: (o["date"], o["number"]))
        lab_from, lab_to = bdate(1), bdate(MAX_DAY)
        cust_orders = defaultdict(list)
        for o in self.orders:
            o["ts"] = datetime.combine(o["date"], time(rng.randint(6, 23), rng.randint(0, 59), rng.randint(0, 59)))
            cust_orders[o["cust"]].append(o)
        for k, os_ in cust_orders.items():       # khách phải đăng ký trước đơn đầu tiên
            c = self.customers[k]
            if c["created_at"] > os_[0]["ts"]:
                old = c["created_at"]
                c["created_at"] = os_[0]["ts"] - timedelta(minutes=15)
                if c["updated_at"] == old:
                    c["updated_at"] = c["created_at"]

        # ---- tài khoản web
        accounts = []
        for k, c in sorted(self.customers.items()):
            if c["orders"] or rng.random() < 0.5:
                accounts.append({"cust": k, "created_at": c["created_at"], "email": c["shop_email"],
                                 "name": f"{c['first_name'].title()} {c['last_name'].title()}", "dup_of": None})
        # ---- tài khoản trùng (cùng một người đăng ký 2 lần, email kiểu alias +shop)
        multi = sorted(k for k, os in cust_orders.items() if len(os) >= 2 and k not in (self.mover, self.gdpr))
        group_lab = [k for k in multi if any(lab_from <= o["date"] <= lab_to for o in cust_orders[k][1:])]
        group_hist = [k for k in multi if cust_orders[k][-1]["date"] < D0 - timedelta(days=10)]
        self.dup_customers = sorted(rng.sample(group_lab, 6) + rng.sample(group_hist, 6))
        dup_accounts = {}
        for k in self.dup_customers:
            os_ = cust_orders[k]
            if k in group_lab:
                pivot = next(o for o in os_[1:] if lab_from <= o["date"] <= lab_to)
            else:
                pivot = os_[1]
            c = self.customers[k]
            local, domain = c["shop_email"].split("@")
            acc = {"cust": k, "created_at": pivot["ts"] - timedelta(hours=2), "email": f"{local}+shop@{domain}",
                   "name": f"{c['first_name'].title()} {c['last_name'].title()}", "dup_of": None}
            accounts.append(acc)
            dup_accounts[k] = acc
            for o in os_:
                if o is pivot or (o["ts"] > pivot["ts"] and rng.random() < 0.5):
                    o["dup_account"] = True
        accounts.sort(key=lambda a: (a["created_at"], a["cust"], a["email"]))
        primary = {}
        for i, a in enumerate(accounts, start=1):
            a["id"] = f"WA{i:06d}"
            if a["email"].split("@")[0].endswith("+shop"):
                continue
            primary[a["cust"]] = a
        for k, acc in dup_accounts.items():
            acc["dup_of"] = primary[k]["id"]
        self.accounts = accounts
        self.primary_account = primary
        self.dup_accounts = dup_accounts

        # ---- đơn hàng
        self.gb_bug_orders, self.p1_orders = [], []
        for o in self.orders:
            o["account"] = (self.dup_accounts[o["cust"]] if o.get("dup_account") else primary[o["cust"]])["id"]
            if o["cust"] == self.mover and o["date"] >= bdate(MOVE_DAY):
                o["tkey"] = CODE_TO_TKEY["DE"]
            terr = self.territories[o["tkey"]]
            o["currency"] = terr["currency"]
            o["payment"] = rng.choices([p for p, _ in PAYMENTS], weights=[w for _, w in PAYMENTS])[0]
            o["cancelled_ts"] = o["ts"] + timedelta(hours=rng.randint(1, 18)) if rng.random() < 0.025 else None
            if o["payment"] == "bank_transfer":
                paid = datetime.combine(o["date"] + timedelta(days=1), time(10, rng.randint(0, 59)))
            else:
                paid = o["ts"] + timedelta(minutes=rng.randint(1, 5))
            o["paid_ts"] = paid if not (o["cancelled_ts"] and o["cancelled_ts"] < paid) else None
            o["restate_day"] = None
            for ln in o["lines"]:
                line_no, pk, qty = ln
                if pk == NEW_PRODUCT_FROM and o["date"] >= bdate(NEW_PRODUCT_DAY + 1) and rng.random() < 0.4:
                    pk = ln[1] = NEW_PRODUCT_KEY
                price = money(self.product_attr(pk, "price", o["date"]) * self.rate(o["currency"], o["date"]))
                ln.extend([self.product_attr(pk, "sku", o["date"]), price])   # [line_no, pk, qty, sku, price]
            if o["tkey"] == CODE_TO_TKEY["GB"] and o["date"] == bdate(GBP_BUG_DAY):
                self.gb_bug_orders.append(o["number"])
                o["restate_day"] = FINAL_DAY
        self.p1_orders = sorted(o["number"] for o in self.orders if o["date"] == bdate(DUP_LOAD_DAY))[:5]
        self.order_by_number = {o["number"]: o for o in self.orders}

    def account_state(self, a, day):
        B = bdate(day)
        if a["created_at"].date() > B:
            return None
        k = a["cust"]
        changes = [a["created_at"]]
        crm_code = None
        sync_ts = datetime.combine(a["created_at"].date() + timedelta(days=1), time(2, 0))
        if a["dup_of"] is None and sync_ts.date() <= B:
            crm_code = self.customers[k]["code"]
            changes.append(sync_ts)
        status, email, merged_into = "active", a["email"], None
        if k == self.gdpr and a["dup_of"] is None and day >= GDPR_DAY:
            status, email = "closed", None
            changes.append(at(bdate(GDPR_DAY), 10))
        if a["dup_of"] and day >= ACCOUNT_MERGE_DAY:
            status, merged_into = "merged", a["dup_of"]
            changes.append(at(bdate(ACCOUNT_MERGE_DAY), 3))
        upd = max(changes)
        return {"web_account_id": a["id"], "email": email, "display_name": a["name"], "crm_customer_code": crm_code,
                "account_status": status, "merged_into_account_id": merged_into, "created_at": a["created_at"],
                "updated_at": upd, "_loaded_at": load_of(upd.date())}

    def order_state(self, o, day):
        B = bdate(day)
        if o["date"] > B:
            return None
        cutoff = datetime.combine(B + timedelta(days=1), time(0))
        changes = [("placed", o["ts"])]
        if o["paid_ts"] and o["paid_ts"] < cutoff:
            changes.append(("paid", o["paid_ts"]))
        if o["cancelled_ts"] and o["cancelled_ts"] < cutoff:
            changes.append(("cancelled", o["cancelled_ts"]))
        for typ, status in (("shipped", "shipped"), ("delivered", "delivered")):
            ts = o.get(f"{typ}_ts")
            if ts and ts < cutoff:
                changes.append((status, ts))
        status, upd = max(changes, key=lambda c: c[1])
        return status, upd

    # ------------------------------------------------------------------ RESELLER: đại lý + file đơn hàng tuần
    def _build_resellers(self, rng):
        codes = []
        for terr, n in RESELLER_WEIGHTS.items():
            codes += [terr] * n
        rng.shuffle(codes)
        self.resellers = []
        used_names = set()
        for i, terr in enumerate(codes, start=1):
            typ = rng.choices(RESELLER_TYPES, weights=[t[1] for t in RESELLER_TYPES])[0]
            city = rng.choice(CITIES[terr])[0]
            while True:
                name = f"{rng.choice(RESELLER_WORDS[0])} {rng.choice(RESELLER_WORDS[1])} {city}"
                if name not in used_names:
                    used_names.add(name)
                    break
            joined = date(2019, 1, 1) + timedelta(days=rng.randint(0, 700))
            self.resellers.append({"code": f"RS{i:04d}", "name": name, "type": typ[0], "territory": terr,
                                   "eff_from": joined, "joined": joined, "discount": round(rng.uniform(*typ[2]), 2),
                                   "p_order": typ[3], "updated_at": at(joined, 9), "visible_day": 0, "history": []})
        # đại lý mới (vào file ngày 6) và đại lý chuyển territory hiệu lực 01/12
        new = {"code": f"RS{len(self.resellers) + 1:04d}", "name": "Velo Cycle Works Manchester",
               "type": "Specialty Bike Shop", "territory": "GB", "eff_from": date(2021, 12, 2), "joined": date(2021, 12, 2),
               "discount": 0.12, "p_order": 0.0, "updated_at": at(bdate(RESELLER_FILE_DAY), 7),
               "visible_day": RESELLER_FILE_DAY, "history": []}
        self.resellers.append(new)
        self.realigned = next(r for r in self.resellers if r["territory"] == "US-SW")
        self.realign_eff = date(2021, 12, 1)
        self.res_by_code = {r["code"]: r for r in self.resellers}

        by_cat = defaultdict(list)
        for k in self.sold_products:
            by_cat[self.subcat_to_cat[self.products[k]["subcat"]]].append(k)
        cat_weights = {1: 50, 4: 30, 3: 20}

        lines = []
        week = date(2020, 12, 28)
        while week <= date(2021, 11, 29):
            file_date = week + timedelta(days=7)
            for r in self.resellers:
                if r is new:
                    continue
                if r["joined"] > week + timedelta(days=6) or rng.random() >= r["p_order"]:
                    continue
                od = week + timedelta(days=rng.randint(0, 4))
                if od < HISTORY_START:
                    continue
                lines.append(self._reseller_order(rng, r, od, file_date, by_cat, cat_weights))
            week += timedelta(days=7)
        lines.append(self._reseller_order(rng, new, date(2021, 12, 3), bdate(RESELLER_FILE_DAY), by_cat, cat_weights))
        lines.sort(key=lambda o: (o["date"], o["reseller"]))
        for i, o in enumerate(lines, start=1):
            o["ref"] = f"RO21-{i:05d}"
        self.reseller_orders = lines
        # P6: file 06/12 bản đầu quên áp chiết khấu cho 3 dòng; ngày 12 đại lý gửi lại bản v2 đúng
        file6 = [(o, ln) for o in lines if o["file_date"] == bdate(RESELLER_FILE_DAY) for ln in o["lines"]]
        self.reseller_bug_lines = [(o["ref"], ln["line_no"]) for o, ln in file6[:3]]

    def reseller_territory(self, r, d: date):
        if r is self.realigned and d >= self.realign_eff:
            return "US-C"
        return r["territory"]

    def _reseller_order(self, rng, r, od, file_date, by_cat, cat_weights):
        terr = self.terr_by_code(self.reseller_territory(r, od))
        cur = terr["currency"]
        picks, n = [], rng.randint(2, 8)
        while len(picks) < n:
            cat = rng.choices(list(cat_weights), weights=list(cat_weights.values()))[0]
            pool = by_cat[cat] + ([NEW_PRODUCT_KEY] if cat == 4 and od > bdate(NEW_PRODUCT_DAY) else [])
            pk = rng.choice(pool)
            if pk not in picks:
                picks.append(pk)
        lines = []
        for i, pk in enumerate(picks, start=1):
            qty = rng.randint(1, 6) if self.subcat_to_cat[self.products[pk]["subcat"]] == 1 else rng.randint(2, 12)
            list_local = self.product_attr(pk, "price", od) * self.rate(cur, od)
            disc = Decimal(str(r["discount"]))
            lines.append({"line_no": i, "pk": pk, "sku": self.product_attr(pk, "sku", od), "qty": qty,
                          "discount": disc, "price": money(list_local * (1 - disc)), "list_price": money(list_local)})
        return {"reseller": r["code"], "date": od, "file_date": file_date, "currency": cur, "lines": lines,
                "tkey": terr["key"]}

    def reseller_state(self, r, day):
        if r["visible_day"] > day:
            return None
        terr, eff, upd = r["territory"], r["eff_from"], r["updated_at"]
        if r is self.realigned and day >= RESELLER_FILE_DAY:
            terr, eff, upd = "US-C", self.realign_eff, at(bdate(RESELLER_FILE_DAY), 7)
        return {"reseller_code": r["code"], "reseller_name": r["name"], "business_type": r["type"],
                "territory_code": terr, "territory_effective_from": eff, "joined_date": r["joined"],
                "updated_at": upd, "_loaded_at": load_of(max(upd.date(), HISTORY_START - timedelta(days=1)))}

    # ------------------------------------------------------------------ WMS: sự kiện kho/vận chuyển
    def _build_wms(self, rng):
        events = []

        def add(ref, typ, ts, terr):
            late = rng.randint(1, 2) if rng.random() < 0.04 else 0
            events.append({"ref": ref, "type": typ, "ts": ts, "wh": WAREHOUSE[terr["continent"]],
                           "carrier": CARRIER[terr["country_code"]], "arrival": ts.date() + timedelta(days=late)})

        for o in self.orders:
            if o["cancelled_ts"] or not o["paid_ts"]:
                continue
            terr = self.territories[o["tkey"]]
            picked = o["paid_ts"] + timedelta(hours=rng.randint(2, 16), minutes=rng.randint(0, 59))
            shipped = picked + timedelta(hours=rng.randint(1, 8), minutes=rng.randint(0, 59))
            lo, hi = TRANSIT_DAYS[terr["continent"]]
            delivered = datetime.combine(shipped.date() + timedelta(days=rng.randint(lo, hi)),
                                         time(rng.randint(9, 19), rng.randint(0, 59)))
            add(o["number"], "picked", picked, terr)
            add(o["number"], "shipped", shipped, terr)
            if rng.random() < 0.02:
                add(o["number"], "delivery_failed", delivered, terr)
                delivered += timedelta(days=1)
            add(o["number"], "delivered", delivered, terr)
            o["shipped_ts"], o["delivered_ts"] = shipped, delivered
        for ro in self.reseller_orders:
            terr = self.territories[ro["tkey"]]
            picked = datetime.combine(ro["date"] + timedelta(days=1), time(rng.randint(8, 11), rng.randint(0, 59)))
            shipped = picked + timedelta(hours=rng.randint(3, 6))
            lo, hi = TRANSIT_DAYS[terr["continent"]]
            delivered = datetime.combine(shipped.date() + timedelta(days=rng.randint(lo, hi)),
                                         time(rng.randint(9, 17), rng.randint(0, 59)))
            for typ, ts in (("picked", picked), ("shipped", shipped), ("delivered", delivered)):
                add(ro["ref"], typ, ts, terr)
        # đơn đại lý của tuần 06/12 → 12/12 (file chỉ về ngày 13/12, sau kịch bản): kho vẫn xuất hàng trước
        future = random.Random(SEED + 50)
        for i, r in enumerate([r for r in self.resellers if r["p_order"] > 0][:8]):
            od = bdate(RESELLER_FILE_DAY) + timedelta(days=i % 4)
            terr = self.terr_by_code(self.reseller_territory(r, od))
            ref = f"RO21-{len(self.reseller_orders) + i + 1:05d}"
            picked = datetime.combine(od + timedelta(days=1), time(future.randint(8, 11), future.randint(0, 59)))
            add(ref, "picked", picked, terr)
            add(ref, "shipped", picked + timedelta(hours=4), terr)
        events.sort(key=lambda e: (e["ts"], e["ref"], e["type"]))
        for i, e in enumerate(events, start=1):
            e["id"] = f"EV{i:08d}"
        self.events = events
        # P6: các sự kiện nạp ngày 9–11 bị gửi lại ở ngày 12; 4 sự kiện quét lỗi không có event_id
        self.resent_events = [e for e in events if bdate(ACCOUNT_MERGE_DAY) <= e["arrival"] <= bdate(GBP_BUG_DAY)]
        cand = [o for o in self.orders if o["date"] == bdate(FINAL_DAY) and o.get("shipped_ts")]
        self.null_id_events = []
        for o in cand[:4]:
            terr = self.territories[o["tkey"]]
            self.null_id_events.append({"id": None, "ref": o["number"], "type": "picked",
                                        "ts": at(bdate(FINAL_DAY), 21, 5), "wh": WAREHOUSE[terr["continent"]],
                                        "carrier": CARRIER[terr["country_code"]], "arrival": bdate(FINAL_DAY)})

    # ------------------------------------------------------------------ RMA: ticket trả hàng
    def _build_rma(self, rng):
        rq = Counter()
        for r in self.returns_src:
            rq[int(r["product_key"])] += int(r["return_quantity"])
        mean_rq = sum(rq.values()) / len(rq)
        tickets = []
        for o in self.orders:
            if not o.get("delivered_ts"):
                continue
            for line_no, pk, qty, _sku, price in o["lines"]:
                w = rq.get(pk, 0) / mean_rq if pk in rq else 0.3
                if rng.random() >= min(0.20, 0.015 * w):
                    continue
                created = o["delivered_ts"] + timedelta(days=rng.randint(2, 20), hours=rng.randint(0, 8))
                rqty = rng.randint(1, qty)
                approved = rng.random() < 0.88
                decided = created + timedelta(days=rng.randint(1, 3), hours=rng.randint(0, 6))
                refunded = decided + timedelta(days=rng.randint(2, 5)) if approved else None
                tickets.append({"order": o["number"], "line_no": line_no, "pk": pk, "qty": rqty,
                                "reason": rng.choices([r for r, _ in RETURN_REASONS],
                                                      weights=[w for _, w in RETURN_REASONS])[0],
                                "created": created, "decided": decided, "approved": approved, "refunded": refunded,
                                "refund_amount": price * rqty, "currency": o["currency"]})
        tickets.sort(key=lambda t: (t["created"], t["order"], t["line_no"]))
        for i, t in enumerate(tickets, start=1):
            t["id"] = f"RMA-{i:06d}"
        self.tickets = tickets

    def ticket_state(self, t, day):
        cutoff = datetime.combine(bdate(day) + timedelta(days=1), time(0))
        if t["created"] >= cutoff:
            return None
        status, upd, refund = "requested", t["created"], None
        if t["decided"] < cutoff:
            status, upd = ("approved" if t["approved"] else "rejected"), t["decided"]
        if t["refunded"] and t["refunded"] < cutoff:
            status, upd, refund = "refunded", t["refunded"], t["refund_amount"]
        # hệ thống CSKH tra SKU HIỆN TẠI của sản phẩm lúc tạo ticket (kể cả cho đơn cũ)
        sku = self.product_attr(t["pk"], "sku", t["created"].date())
        return {"ticket_id": t["id"], "order_number": t["order"], "sku": sku, "quantity": t["qty"],
                "reason": t["reason"], "status": status, "refund_amount": refund,
                "currency_code": t["currency"] if refund is not None else None, "created_at": t["created"],
                "updated_at": upd, "_loaded_at": load_of(upd.date())}

    # ------------------------------------------------------------------ nhật ký
    def _build_notes(self):
        for d, msg in PUBLIC_NOTES.items():
            self.notes[d].append((msg, False))
        for d in range(STABLE_DAY + 1, MAX_DAY + 1):
            self.notes[d].append((NORMAL_NOTE, False))
        recode = ", ".join(f"{o} → {n} (product_key {k})" for o, n, k, _ in self.sku_recodes)
        hidden = {
            DUP_LOAD_DAY: f"SỰ CỐ P1 — connector shop retry giữa chừng: 5 đơn {self.p1_orders} bị nạp 2 lần "
                          "(shop.orders và shop.order_lines có 2 dòng giống hệt nhau, cùng _loaded_at).",
            CRM_RENAME_DAY: "SỰ CỐ P2 — CRM nâng cấp phiên bản: cột crm.customers.email đổi tên thành email_address "
                            "(cả bảng, kể cả các extract cũ). Model đọc cột email sẽ lỗi.",
            ACCOUNT_MERGE_DAY: f"SỰ CỐ P3 — shop chạy job gộp tài khoản trùng: {len(self.dup_accounts)} tài khoản alias "
                               "'+shop' chuyển account_status = 'merged', cột MỚI merged_into_account_id trỏ về tài "
                               "khoản chính. Đơn của tài khoản alias (crm_customer_code NULL) giờ phải quy về đúng khách. "
                               "Cùng ngày CRM xoá địa chỉ billing của 2 khách (multi-active satellite).",
            SKU_RECODE_DAY: f"SỰ CỐ P4 — ERP đổi mã SKU: {recode}. erp.sku_changes có dòng đầu tiên. Từ hôm nay shop, "
                            "đại lý và CSKH (rma, kể cả ticket của đơn cũ) dùng SKU mới. hub_product khoá theo SKU sẽ "
                            "tách 1 sản phẩm thành 2.",
            GBP_BUG_DAY: f"SỰ CỐ P5 — bản phát hành app lỗi: {len(self.gb_bug_orders)} đơn GB ngày {bdate(GBP_BUG_DAY)} "
                         "ghi unit_price theo PENCE (x100). Sẽ được restate ngày 12.",
            FINAL_DAY: f"SỰ CỐ P6 — WMS gửi lại (at-least-once) {len(self.resent_events)} sự kiện đã nạp ngày 9–11 "
                       "(cùng event_id, _loaded_at mới) và 4 sự kiện quét lỗi có event_id NULL. Đồng thời: shop RESTATE "
                       "các dòng đơn GB ngày 11 (thêm dòng mới đúng giá, _loaded_at mới); đại lý gửi lại file 06/12 "
                       f"bản v2 sửa {len(self.reseller_bug_lines)} dòng quên áp chiết khấu. Hết kịch bản.",
        }
        for d, msg in hidden.items():
            self.notes[d].append((msg, True))


# =========================================================================== GHI VÀO DUCKDB

def write_table(con, schema, table, columns, rows):
    """columns: list (tên, kiểu SQL). Ghi qua CSV để nhanh; '' = NULL."""
    CACHE.mkdir(exist_ok=True)
    path = CACHE / f"{schema}.{table}.csv"
    with open(path, "w", newline="", encoding="utf-8") as f:
        wr = csv.writer(f)
        wr.writerow([c for c, _ in columns])
        for r in rows:
            wr.writerow(["" if v is None else v for v in r])
    types = ", ".join(f"'{c}': '{t}'" for c, t in columns)
    con.execute(f'drop table if exists {schema}."{table}"')
    con.execute(f"""create table {schema}."{table}" as
                    select * from read_csv('{path.as_posix()}', header=true, columns={{{types}}}, nullstr='',
                                           quote='"', escape='"', auto_detect=false)""")


def materialize(con, w: World, day: int):
    B = bdate(day)
    for s in SOURCE_SCHEMAS:
        con.execute(f"create schema if not exists {s}")
    ref_load = load_of(HISTORY_START - timedelta(days=1))

    # ---------------------------------------------------------------- erp
    write_table(con, "erp", "product_categories",
                [("product_category_key", "INTEGER"), ("category_name", "VARCHAR"), ("_loaded_at", "TIMESTAMP")],
                [(k, n, ref_load) for k, n in w.categories])
    write_table(con, "erp", "product_subcategories",
                [("product_subcategory_key", "INTEGER"), ("subcategory_name", "VARCHAR"),
                 ("product_category_key", "INTEGER"), ("_loaded_at", "TIMESTAMP")],
                [(k, n, c, ref_load) for k, n, c in w.subcategories])
    write_table(con, "erp", "territories",
                [("sales_territory_key", "INTEGER"), ("territory_code", "VARCHAR"), ("region", "VARCHAR"),
                 ("country", "VARCHAR"), ("continent", "VARCHAR"), ("currency_code", "VARCHAR"),
                 ("_loaded_at", "TIMESTAMP")],
                [(t["key"], t["code"], t["region"], t["country"], t["continent"], t["currency"], ref_load)
                 for t in w.territories.values()])
    rows = []
    for k in sorted(w.products):
        p = w.product_state(k, day)
        if p:
            rows.append((k, p["sku"], p["name"], p["model"], p["description"], p["color"], p["size"], p["style"],
                         p["subcat"], p["cost"], p["price"], p["updated_at"], p["_loaded_at"]))
    write_table(con, "erp", "products",
                [("product_key", "INTEGER"), ("product_sku", "VARCHAR"), ("product_name", "VARCHAR"),
                 ("model_name", "VARCHAR"), ("product_description", "VARCHAR"), ("product_color", "VARCHAR"),
                 ("product_size", "VARCHAR"), ("product_style", "VARCHAR"), ("product_subcategory_key", "INTEGER"),
                 ("standard_cost", "DECIMAL(12,4)"), ("list_price", "DECIMAL(12,4)"), ("updated_at", "TIMESTAMP"),
                 ("_loaded_at", "TIMESTAMP")], rows)
    write_table(con, "erp", "sku_changes",
                [("old_sku", "VARCHAR"), ("new_sku", "VARCHAR"), ("product_key", "INTEGER"),
                 ("effective_date", "DATE"), ("_loaded_at", "TIMESTAMP")],
                [(o, n, k, eff, load_of(eff)) for o, n, k, eff in w.sku_recodes if day >= SKU_RECODE_DAY])

    # ---------------------------------------------------------------- crm (extract đầy đủ mỗi ngày, nối thêm)
    email_col = "email_address" if day >= CRM_RENAME_DAY else "email"
    crows, arows = [], []
    for e in range(day + 1):
        ext, lt = bdate(e), load_ts(e)
        for k in sorted(w.customers):
            st = w.customer_state(k, e)
            if not st:
                continue
            crows.append((st["code"], st["title"], st["first_name"], st["last_name"], st["birth_date"],
                          st["marital_status"], st["gender"], st["email"], st["annual_income"], st["total_children"],
                          st["education_level"], st["occupation"], st["home_owner"], st["territory_code"],
                          st["created_at"], st["updated_at"], ext, lt))
            for typ, (line1, city, state, postal, country) in sorted(w.address_state(k, e).items()):
                arows.append((st["code"], typ, line1, city, state, postal, country, ext, lt))
    write_table(con, "crm", "customers",
                [("customer_code", "VARCHAR"), ("title", "VARCHAR"), ("first_name", "VARCHAR"),
                 ("last_name", "VARCHAR"), ("birth_date", "DATE"), ("marital_status", "VARCHAR"),
                 ("gender", "VARCHAR"), (email_col, "VARCHAR"), ("annual_income", "DECIMAL(12,2)"),
                 ("total_children", "INTEGER"), ("education_level", "VARCHAR"), ("occupation", "VARCHAR"),
                 ("home_owner", "VARCHAR"), ("territory_code", "VARCHAR"), ("created_at", "TIMESTAMP"),
                 ("updated_at", "TIMESTAMP"), ("_extract_date", "DATE"), ("_loaded_at", "TIMESTAMP")], crows)
    write_table(con, "crm", "customer_addresses",
                [("customer_code", "VARCHAR"), ("address_type", "VARCHAR"), ("address_line1", "VARCHAR"),
                 ("city", "VARCHAR"), ("state_province", "VARCHAR"), ("postal_code", "VARCHAR"),
                 ("country_code", "VARCHAR"), ("_extract_date", "DATE"), ("_loaded_at", "TIMESTAMP")], arows)

    # ---------------------------------------------------------------- shop
    acc_cols = [("web_account_id", "VARCHAR"), ("email", "VARCHAR"), ("display_name", "VARCHAR"),
                ("crm_customer_code", "VARCHAR"), ("account_status", "VARCHAR")]
    if day >= ACCOUNT_MERGE_DAY:
        acc_cols.append(("merged_into_account_id", "VARCHAR"))
    acc_cols += [("created_at", "TIMESTAMP"), ("updated_at", "TIMESTAMP"), ("_loaded_at", "TIMESTAMP")]
    rows = []
    for a in w.accounts:
        st = w.account_state(a, day)
        if st:
            rows.append(tuple(st[c] for c, _ in acc_cols))
    write_table(con, "shop", "accounts", acc_cols, rows)

    orows, lrows = [], []
    for o in w.orders:
        if o["date"] > B:
            break
        status, upd = w.order_state(o, day)
        orow = (o["number"], o["account"], o["tkey"], o["currency"], o["ts"], o["payment"], status, upd,
                load_of(upd.date()))
        copies = 2 if o["number"] in w.p1_orders and day >= DUP_LOAD_DAY else 1
        orows += [orow] * copies
        first_load = load_of(o["date"])
        for line_no, _pk, qty, sku, price in o["lines"]:
            bad = price * 100 if o["restate_day"] else price
            lrows += [(o["number"], line_no, sku, qty, bad, first_load)] * copies
            if o["restate_day"] and day >= o["restate_day"]:
                lrows.append((o["number"], line_no, sku, qty, price, load_ts(o["restate_day"])))
    write_table(con, "shop", "orders",
                [("order_number", "VARCHAR"), ("web_account_id", "VARCHAR"), ("sales_territory_key", "INTEGER"),
                 ("currency_code", "VARCHAR"), ("order_ts", "TIMESTAMP"), ("payment_method", "VARCHAR"),
                 ("status", "VARCHAR"), ("updated_at", "TIMESTAMP"), ("_loaded_at", "TIMESTAMP")], orows)
    write_table(con, "shop", "order_lines",
                [("order_number", "VARCHAR"), ("line_no", "INTEGER"), ("sku", "VARCHAR"), ("quantity", "INTEGER"),
                 ("unit_price", "DECIMAL(14,2)"), ("_loaded_at", "TIMESTAMP")], lrows)

    # ---------------------------------------------------------------- reseller
    rows = [tuple(st.values()) for r in w.resellers if (st := w.reseller_state(r, day))]
    write_table(con, "reseller", "resellers",
                [("reseller_code", "VARCHAR"), ("reseller_name", "VARCHAR"), ("business_type", "VARCHAR"),
                 ("territory_code", "VARCHAR"), ("territory_effective_from", "DATE"), ("joined_date", "DATE"),
                 ("updated_at", "TIMESTAMP"), ("_loaded_at", "TIMESTAMP")], rows)
    rows = []
    bug = set(w.reseller_bug_lines)
    for ro in w.reseller_orders:
        if ro["file_date"] > B:
            continue
        fname = f"reseller_orders_{ro['file_date']:%Y%m%d}.csv"
        for ln in ro["lines"]:
            price, disc = ln["price"], ln["discount"]
            if (ro["ref"], ln["line_no"]) in bug:
                price, disc = ln["list_price"], Decimal("0.00")
            rows.append((ro["ref"], ln["line_no"], ro["reseller"], ro["date"], ln["sku"], ln["qty"], price, disc,
                         ro["currency"], fname, load_of(ro["file_date"])))
            if ro["file_date"] == bdate(RESELLER_FILE_DAY) and day >= FINAL_DAY:
                rows.append((ro["ref"], ln["line_no"], ro["reseller"], ro["date"], ln["sku"], ln["qty"], ln["price"],
                             ln["discount"], ro["currency"], fname.replace(".csv", "_v2.csv"), load_ts(FINAL_DAY)))
    write_table(con, "reseller", "order_lines",
                [("order_ref", "VARCHAR"), ("line_no", "INTEGER"), ("reseller_code", "VARCHAR"),
                 ("order_date", "DATE"), ("sku", "VARCHAR"), ("quantity", "INTEGER"), ("unit_price", "DECIMAL(14,2)"),
                 ("discount_pct", "DECIMAL(4,2)"), ("currency_code", "VARCHAR"), ("_file_name", "VARCHAR"),
                 ("_loaded_at", "TIMESTAMP")], rows)

    # ---------------------------------------------------------------- wms
    def ev_row(e, loaded):
        return (e["id"], e["ref"], e["type"], e["ts"], e["wh"], e["carrier"], loaded)
    rows = [ev_row(e, load_of(e["arrival"])) for e in w.events if e["arrival"] <= B]
    if day >= FINAL_DAY:
        rows += [ev_row(e, load_ts(FINAL_DAY)) for e in w.resent_events]
        rows += [ev_row(e, load_ts(FINAL_DAY)) for e in w.null_id_events]
    write_table(con, "wms", "shipment_events",
                [("event_id", "VARCHAR"), ("order_ref", "VARCHAR"), ("event_type", "VARCHAR"),
                 ("event_ts", "TIMESTAMP"), ("warehouse_code", "VARCHAR"), ("carrier", "VARCHAR"),
                 ("_loaded_at", "TIMESTAMP")], rows)

    # ---------------------------------------------------------------- rma
    rows = [tuple(st.values()) for t in w.tickets if (st := w.ticket_state(t, day))]
    write_table(con, "rma", "return_tickets",
                [("ticket_id", "VARCHAR"), ("order_number", "VARCHAR"), ("sku", "VARCHAR"), ("quantity", "INTEGER"),
                 ("reason", "VARCHAR"), ("status", "VARCHAR"), ("refund_amount", "DECIMAL(14,2)"),
                 ("currency_code", "VARCHAR"), ("created_at", "TIMESTAMP"), ("updated_at", "TIMESTAMP"),
                 ("_loaded_at", "TIMESTAMP")], rows)

    # ---------------------------------------------------------------- ref
    rows = [(d, "USD", cur, r, load_of(d)) for (cur, d), r in sorted(w.fx.items(), key=lambda x: (x[0][1], x[0][0]))
            if HISTORY_START - timedelta(days=7) <= d <= B]
    write_table(con, "ref", "fx_rates",
                [("rate_date", "DATE"), ("base_currency", "VARCHAR"), ("quote_currency", "VARCHAR"),
                 ("units_per_usd", "DECIMAL(12,6)"), ("_loaded_at", "TIMESTAMP")], rows)
    write_table(con, "ref", "calendar", [("calendar_date", "DATE"), ("_loaded_at", "TIMESTAMP")],
                [(d, ref_load) for d in w.calendar])

    # ---------------------------------------------------------------- _lab (chỉ để chấm / điều khiển)
    con.execute("create or replace table _lab.state as select ?::int as day, ?::date as bdate, ?::timestamp as lab_now",
                [day, B, lab_now(day)])
    rows, seq = [], 0
    for d in range(day + 1):
        for msg, hidden in w.notes.get(d, []):
            seq += 1
            rows.append((d, seq, msg, hidden))
    write_table(con, "_lab", "log", [("day", "INTEGER"), ("seq", "INTEGER"), ("message", "VARCHAR"),
                                     ("hidden", "BOOLEAN")], rows)
    hist = []
    for r in w.resellers:
        if r is w.realigned:
            hist += [(r["code"], r["territory"], date(1900, 1, 1), w.realign_eff - timedelta(days=1)),
                     (r["code"], "US-C", w.realign_eff, date(9999, 12, 31))]
        else:
            hist.append((r["code"], r["territory"], date(1900, 1, 1), date(9999, 12, 31)))
    write_table(con, "_lab", "reseller_territory_history",
                [("reseller_code", "VARCHAR"), ("territory_code", "VARCHAR"), ("valid_from", "DATE"),
                 ("valid_to", "DATE")], hist)


# =========================================================================== CLI

def connect(read_only=False):
    try:
        return duckdb.connect(str(DB_PATH), read_only=read_only)
    except duckdb.IOException as e:
        sys.exit(f"Không mở được {DB_PATH}: {e}\n→ Đóng DBeaver / duckdb CLI / tiến trình dbt khác đang giữ file rồi thử lại.")


def current_day(con):
    try:
        return con.execute("select day from _lab.state").fetchone()[0]
    except duckdb.Error:
        return None


def wipe_database():
    for f in (DB_PATH, DB_PATH.with_name(DB_PATH.name + ".wal")):
        f.unlink(missing_ok=True)


def go(day: int, fresh: bool):
    if fresh:
        wipe_database()
    w = World()
    con = connect()
    try:
        con.execute("begin")
        materialize(con, w, day)
        con.execute("commit")
    finally:
        con.close()
    print(f"=== NGÀY {day}: nghiệp vụ {bdate(day):%a %d/%m/%Y}, connector nạp lúc {load_ts(day):%d/%m %H:%M}, "
          f"'bây giờ' = {lab_now(day):%d/%m %H:%M} ===")
    notes = w.notes.get(day, [])
    for msg, hidden in notes:
        if not hidden:
            print(f"  • {msg}")
    if any(h for _, h in notes):
        print("  🚨 Có chuyện bất thường ở nguồn hôm nay. Hãy build, đọc lỗi/test, điều tra.")
        print("     (Bí quá: python scripts/simulate.py status --reveal)")
    if day == STABLE_DAY:
        print(f"\n✅ Hết giai đoạn xây dựng. Từ ngày {STABLE_DAY + 1} là giai đoạn sự cố.")


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    if cmd == "reset":
        go(0, fresh=True)
        print("\n(Đã xoá toàn bộ lab.duckdb: mọi model dbt cũ cũng mất, build lại từ đầu.)")
    elif cmd == "next":
        if not DB_PATH.exists():
            sys.exit("Chưa có dữ liệu. Chạy: python scripts/simulate.py reset")
        con = connect(read_only=True)
        day = current_day(con)
        con.close()
        if day is None:
            sys.exit("lab.duckdb không có _lab.state. Chạy: python scripts/simulate.py reset")
        if day >= MAX_DAY:
            sys.exit(f"Đã ở ngày cuối ({MAX_DAY}). Muốn làm lại: reset hoặc ./scripts/replay.sh")
        go(day + 1, fresh=False)
    elif cmd == "goto":
        n = int(argv[2])
        if not 0 <= n <= MAX_DAY:
            sys.exit(f"N phải trong khoảng 0..{MAX_DAY}")
        go(n, fresh=True)
        print("\n⚠️  Đã nhảy thẳng tới ngày này: raw vault / snapshot sẽ KHÔNG thấy trạng thái các ngày ở giữa.")
    elif cmd == "status":
        if not DB_PATH.exists():
            print("Chưa có dữ liệu. Chạy: python scripts/simulate.py reset")
            return
        con = connect(read_only=True)
        day = current_day(con)
        if day is None:
            print("lab.duckdb không có _lab.state")
            return
        reveal = "--reveal" in argv
        print(f"Đang ở NGÀY {day}/{MAX_DAY} (nghiệp vụ {bdate(day):%d/%m/%Y}). Các sự kiện đã xảy ra:")
        for d, msg, hidden in con.execute("select day, message, hidden from _lab.log order by day, seq").fetchall():
            if hidden and not reveal:
                print(f"  [ngày {d}] 🚨 (sự cố bị ẩn — thêm --reveal để xem)")
            else:
                print(f"  [ngày {d}] {msg}")
        con.close()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
