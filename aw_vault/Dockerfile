FROM quay.io/astronomer/astro-runtime:12.4.0
# Lệnh FROM ở trên đã tự copy toàn bộ project (trừ .dockerignore) vào /usr/local/airflow
# và pip install requirements.txt (chỉ astronomer-cosmos) vào môi trường Airflow.

# dbt chạy trong venv riêng để không đụng dependency của Airflow.
# Pin đúng phiên bản đang dùng ở máy local (xem requirements-local.txt):
#   duckdb phải khớp để đọc được file lab.duckdb mà simulate.py tạo ra.
# load_snowflake.py cũng chạy bằng venv này (duckdb + snowflake-connector đã có sẵn).
USER root
RUN python -m venv /opt/dbt_venv && \
    /opt/dbt_venv/bin/pip install --no-cache-dir \
        dbt-core==1.12.7 \
        dbt-duckdb==1.11.1 \
        dbt-snowflake==1.12.5 \
        duckdb==1.5.6 \
        "snowflake-connector-python[pandas]" \
        cryptography && \
    chown -R astro:0 /opt/dbt_venv
USER astro

# Đường dẫn trong container. Ở máy local không đặt các biến này nên profiles.yml dùng giá trị mặc định.
ENV DBT_PROFILES_DIR=/usr/local/airflow \
    DUCKDB_PATH=/usr/local/airflow/lab.duckdb \
    SNOWFLAKE_PRIVATE_KEY_PATH=/usr/local/airflow/secrets/rsa_key.p8

# Cài package dbt và tạo target/manifest.json lúc build: Cosmos dựng graph task từ manifest này.
RUN /opt/dbt_venv/bin/dbt deps && /opt/dbt_venv/bin/dbt parse --target dev
