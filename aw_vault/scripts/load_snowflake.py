#!/usr/bin/env python3
"""Đẩy các bảng nguồn của NGÀY HIỆN TẠI từ lab.duckdb lên Snowflake (thay thế toàn bộ bảng).

Chạy từ thư mục aw_vault/, sau mỗi lần `simulate.py reset/next/goto`:
  python scripts/load_snowflake.py             # nạp lên Snowflake
  python scripts/load_snowflake.py --dry-run   # chỉ liệt kê bảng / số dòng sẽ nạp, không kết nối

Mỗi schema nguồn X (erp, crm, ...) → schema <AW_RAW_SCHEMA_PREFIX>X trên Snowflake (mặc định AWV_ERP, AWV_CRM, ...).
Bảng được ghi đè hoàn toàn mỗi lần: raw trên Snowflake luôn giống hệt raw trong DuckDB ở ngày đó, kể cả
các thay đổi schema (đổi tên cột, thêm cột) của kịch bản. Schema _lab không được đẩy lên.

Biến môi trường (mặc định khớp dbt_project/profiles.yml cũ của adventure_works):
  SNOWFLAKE_ACCOUNT, SNOWFLAKE_DATABASE (dùng chung với dbt),
  SNOWFLAKE_LOADER_USER / _ROLE / _WAREHOUSE (mặc định INGEST / LOADER / LOAD_WH, khác user của dbt),
  SNOWFLAKE_PRIVATE_KEY_PATH (key-pair, PKCS#8), SNOWFLAKE_PRIVATE_KEY_PASSPHRASE (nếu key có mật khẩu),
  AW_RAW_SCHEMA_PREFIX (mặc định AWV_)
"""
import os
import sys
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent.parent
DB_PATH = ROOT / "lab.duckdb"
SOURCE_SCHEMAS = ["erp", "crm", "shop", "reseller", "wms", "rma", "ref"]


def env(name, default=None):
    v = os.environ.get(name, default)
    if v is None:
        sys.exit(f"Thiếu biến môi trường {name}")
    return v


def source_tables(con):
    return con.execute(
        f"select table_schema, table_name from information_schema.tables "
        f"where table_schema in ({', '.join(repr(s) for s in SOURCE_SCHEMAS)}) order by 1, 2").fetchall()


def connect_snowflake():
    import snowflake.connector
    from cryptography.hazmat.primitives import serialization

    key_path = Path(env("SNOWFLAKE_PRIVATE_KEY_PATH", str(ROOT / "secrets" / "rsa_key.p8")))
    passphrase = os.environ.get("SNOWFLAKE_PRIVATE_KEY_PASSPHRASE")
    key = serialization.load_pem_private_key(key_path.read_bytes(),
                                             password=passphrase.encode() if passphrase else None)
    der = key.private_bytes(encoding=serialization.Encoding.DER, format=serialization.PrivateFormat.PKCS8,
                            encryption_algorithm=serialization.NoEncryption())
    # Nạp raw bằng user/role riêng (INGEST/LOADER, xem scripts/snowflake_setup.sql), KHÔNG dùng
    # SNOWFLAKE_USER/ROLE/WAREHOUSE của dbt: schema AWV_* thuộc LOADER, role TRANSFORM chỉ được đọc.
    return snowflake.connector.connect(
        account=env("SNOWFLAKE_ACCOUNT", "uzxobvc-xu74439"), user=env("SNOWFLAKE_LOADER_USER", "INGEST"),
        role=env("SNOWFLAKE_LOADER_ROLE", "LOADER"), warehouse=env("SNOWFLAKE_LOADER_WAREHOUSE", "LOAD_WH"),
        database=env("SNOWFLAKE_DATABASE", "ADVENTUREWORKS"), private_key=der,
        session_parameters={"QUERY_TAG": "aw_vault_load_raw"})


def main(argv):
    dry = "--dry-run" in argv
    if not DB_PATH.exists():
        sys.exit("Chưa có lab.duckdb. Chạy: python scripts/simulate.py reset")
    con = duckdb.connect(str(DB_PATH), read_only=True)
    day = con.execute("select day from _lab.state").fetchone()[0]
    prefix = env("AW_RAW_SCHEMA_PREFIX", "AWV_").upper()
    database = env("SNOWFLAKE_DATABASE", "ADVENTUREWORKS").upper()
    tables = source_tables(con)
    print(f"Ngày {day}: {len(tables)} bảng → Snowflake {database}.{prefix}*" + (" (dry-run)" if dry else ""))
    if dry:
        for s, t in tables:
            n = con.execute(f'select count(*) from {s}."{t}"').fetchone()[0]
            print(f"  {s}.{t:24s} → {database}.{prefix}{s.upper()}.{t.upper():24s} {n:>8} dòng")
        return

    from snowflake.connector.pandas_tools import write_pandas
    sf = connect_snowflake()
    try:
        cur = sf.cursor()
        for schema in SOURCE_SCHEMAS:
            cur.execute(f"create schema if not exists {database}.{prefix}{schema.upper()}")
        for s, t in tables:
            df = con.execute(f'select * from {s}."{t}"').fetchdf()
            df.columns = [c.upper() for c in df.columns]
            target_schema = f"{prefix}{s.upper()}"
            if df.empty:   # write_pandas không tạo được bảng từ DataFrame rỗng: tạo bảng rỗng bằng DDL
                cols = con.execute(f"select column_name, data_type from information_schema.columns "
                                   f"where table_schema = ? and table_name = ? order by ordinal_position",
                                   [s, t]).fetchall()
                ddl = ", ".join(f"{c.upper()} {typ.replace('INTEGER', 'NUMBER(38,0)')}" for c, typ in cols)
                cur.execute(f"create or replace table {database}.{target_schema}.{t.upper()} ({ddl})")
                print(f"  {s}.{t:24s} → {target_schema}.{t.upper()} (rỗng)")
                continue
            ok, _, nrows, _ = write_pandas(sf, df, t.upper(), database=database, schema=target_schema,
                                           auto_create_table=True, overwrite=True, quote_identifiers=False,
                                           use_logical_type=True)
            print(f"  {s}.{t:24s} → {target_schema}.{t.upper():24s} {nrows:>8} dòng" + ("" if ok else "  ⚠️ LỖI"))
    finally:
        sf.close()
        con.close()


if __name__ == "__main__":
    main(sys.argv)
