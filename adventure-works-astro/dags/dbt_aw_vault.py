from datetime import datetime
from pathlib import Path

from airflow.decorators import dag
from cosmos import DbtTaskGroup, RenderConfig, ProjectConfig, ProfileConfig, ExecutionConfig
from cosmos.constants import ExecutionMode, LoadMode

DBT_PROJECT_PATH = Path("/usr/local/airflow/include/dbt")
DBT_MANIFEST_PATH = DBT_PROJECT_PATH / "target" / "manifest.json"
DBT_VENV_PATH = Path("/opt/dbt_venv")

profile_config = ProfileConfig(
    profile_name="aw_vault",
    target_name="dev",
    profiles_yml_filepath=DBT_PROJECT_PATH / "profiles.yml",
)

execution_config = ExecutionConfig(
    execution_mode=ExecutionMode.VIRTUALENV,
    virtualenv_dir=DBT_VENV_PATH,
    dbt_executable_path="/opt/dbt_venv/bin/dbt",
)


@dag(
    dag_id="dbt_aw_vault_v2",
    start_date=datetime(2024, 1, 1),
    schedule="@daily",
    catchup=False,
    tags=["dbt", "adventure_works"],
)

def dbt_aw_vault_v2():
    staging = DbtTaskGroup(
        group_id="staging",
        project_config=ProjectConfig(dbt_project_path=DBT_PROJECT_PATH, manifest_path=DBT_MANIFEST_PATH),
        profile_config=profile_config,
        execution_config=execution_config,
        render_config=RenderConfig(select=["path:models/staging"], load_method=LoadMode.DBT_MANIFEST),
        operator_args={"install_deps": True},
    )

    raw_vault = DbtTaskGroup(
        group_id="raw_vault",
        project_config=ProjectConfig(dbt_project_path=DBT_PROJECT_PATH, manifest_path=DBT_MANIFEST_PATH),
        profile_config=profile_config,
        execution_config=execution_config,
        render_config=RenderConfig(select=["path:models/raw_vault"], load_method=LoadMode.DBT_MANIFEST),
        operator_args={"install_deps": True},
    )

    business_vault = DbtTaskGroup(
        group_id="business_vault",
        project_config=ProjectConfig(dbt_project_path=DBT_PROJECT_PATH, manifest_path=DBT_MANIFEST_PATH),
        profile_config=profile_config,
        execution_config=execution_config,
        render_config=RenderConfig(select=["path:models/business_vault"], load_method=LoadMode.DBT_MANIFEST),
        operator_args={"install_deps": True},
    )

    information_marts = DbtTaskGroup(
        group_id="information_marts",
        project_config=ProjectConfig(dbt_project_path=DBT_PROJECT_PATH, manifest_path=DBT_MANIFEST_PATH),
        profile_config=profile_config,
        execution_config=execution_config,
        render_config=RenderConfig(select=["path:models/information_marts"], load_method=LoadMode.DBT_MANIFEST),
        operator_args={"install_deps": True},
    )

    staging >> raw_vault >> business_vault >> information_marts

dbt_aw_vault_v2()
