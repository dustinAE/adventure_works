"""Chạy dbt project aw_vault bằng Cosmos, theo 4 tầng: staging → raw_vault → business_vault → information_marts.

aw_vault chính là project Astro: code dbt nằm ngay ở /usr/local/airflow (không còn bản copy nào khác).

2 DAG, chạy tay (schedule=None) vì "ngày" của lab do simulate.py quyết định, không phải đồng hồ:
- aw_vault_duckdb:    dbt build target dev vào lab.duckdb (mount từ máy, check.py chấm được ngay).
- aw_vault_snowflake: đẩy raw lab.duckdb → Snowflake (scripts/load_snowflake.py) rồi dbt build target snowflake.
"""
from datetime import datetime
from pathlib import Path

from airflow.decorators import dag
from airflow.models.baseoperator import chain
from airflow.operators.bash import BashOperator
from cosmos import DbtTaskGroup, ExecutionConfig, ProfileConfig, ProjectConfig, RenderConfig
from cosmos.constants import LoadMode

PROJECT_DIR = Path("/usr/local/airflow")
DBT_VENV = Path("/opt/dbt_venv/bin")
LAYERS = ["staging", "raw_vault", "business_vault", "information_marts"]

project_config = ProjectConfig(
    dbt_project_path=PROJECT_DIR,
    manifest_path=PROJECT_DIR / "target" / "manifest.json",  # tạo lúc build image (Dockerfile: dbt parse)
)
execution_config = ExecutionConfig(dbt_executable_path=str(DBT_VENV / "dbt"))


def dbt_layers(target: str) -> list[DbtTaskGroup]:
    profile_config = ProfileConfig(
        profile_name="aw_vault",
        target_name=target,
        profiles_yml_filepath=PROJECT_DIR / "profiles.yml",
    )
    groups = [
        DbtTaskGroup(
            group_id=layer,
            project_config=project_config,
            profile_config=profile_config,
            execution_config=execution_config,
            render_config=RenderConfig(select=[f"path:models/{layer}"], load_method=LoadMode.DBT_MANIFEST),
            operator_args={"install_deps": False},  # dbt_packages đã cài sẵn trong image
        )
        for layer in LAYERS
    ]
    chain(*groups)
    return groups


@dag(
    dag_id="aw_vault_duckdb",
    start_date=datetime(2024, 1, 1),
    schedule=None,
    catchup=False,
    max_active_tasks=1,  # DuckDB chỉ cho 1 tiến trình ghi: chạy từng model một
    tags=["dbt", "adventure_works", "duckdb"],
)
def aw_vault_duckdb():
    dbt_layers("dev")


@dag(
    dag_id="aw_vault_snowflake",
    start_date=datetime(2024, 1, 1),
    schedule=None,
    catchup=False,
    tags=["dbt", "adventure_works", "snowflake"],
)
def aw_vault_snowflake():
    load_raw = BashOperator(
        task_id="load_raw_to_snowflake",
        bash_command=f"cd {PROJECT_DIR} && {DBT_VENV / 'python'} scripts/load_snowflake.py",
    )
    layers = dbt_layers("snowflake")
    load_raw >> layers[0]


aw_vault_duckdb()
aw_vault_snowflake()
