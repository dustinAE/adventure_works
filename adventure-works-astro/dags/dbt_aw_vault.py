from datetime import datetime
from pathlib import Path

from cosmos import DbtDag, ProjectConfig, ProfileConfig, ExecutionConfig
from cosmos.constants import ExecutionMode

DBT_PROJECT_PATH = Path("/opt/airflow/include/dbt")
DBT_VENV_PATH = Path("/opt/dbt_venv")

profile_config = ProfileConfig(
    profile_name="aw_vault",
    target_name="dev",
    profiles_yml_filepath=DBT_PROJECT_PATH / "profiles.yml",
)

execution_config = ExecutionConfig(
    execution_mode=ExecutionMode.VIRTUALENV,
    virtualenv_dir=DBT_VENV_PATH,
)

dbt_aw_vault = DbtDag(
    project_config=ProjectConfig(dbt_project_path=DBT_PROJECT_PATH),
    profile_config=profile_config,
    execution_config=execution_config,
    operator_args={"install_deps": True},
    schedule_interval="@daily",
    start_date=datetime(2024, 1, 1),
    catchup=False,
    dag_id="dbt_aw_vault",
    tags=["dbt", "adventure_works"],
)