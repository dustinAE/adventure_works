Đặt private key Snowflake (PKCS#8) vào đây với tên `rsa_key.p8`.

- Thư mục này được mount read-only vào container Airflow tại `/usr/local/airflow/secrets`
  (xem `docker-compose.override.yml`), và bị loại khỏi git (`.gitignore`) lẫn image (`.dockerignore`).
- Chỉ DAG `aw_vault_snowflake` cần key này. DAG `aw_vault_duckdb` chạy được khi thư mục trống.
