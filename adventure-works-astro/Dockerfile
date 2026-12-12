FROM quay.io/astronomer/astro-runtime:12.4.0

USER root
RUN python -m venv /opt/dbt_venv && \
    /opt/dbt_venv/bin/pip install --no-cache-dir \
        dbt-duckdb==1.11.1 \
        dbt-core==1.12.7 && \
    chown -R astro:0 /opt/dbt_venv
USER astro