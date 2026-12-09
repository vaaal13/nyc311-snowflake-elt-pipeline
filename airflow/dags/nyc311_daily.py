"""Daily NYC 311 pipeline: land both API sources, then build and test the warehouse."""

from datetime import datetime, timedelta

from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import DAG

PROJECT_DIR = "/opt/airflow/project"

with DAG(
    dag_id="nyc311_daily",
    description="Load 311 requests and weather into RAW, then run dbt",
    # The city publishes its daily batch around 02:30 UTC
    schedule="0 9 * * *",
    start_date=datetime(2026, 12, 8),
    catchup=False,
    max_active_runs=1,
    default_args={
        "retries": 2,
        "retry_delay": timedelta(minutes=5),
    },
    tags=["nyc311"],
) as dag:

    # Reload yesterday as well as today so a batch that was still being
    # published during the previous run is picked up complete.
    load_nyc311 = BashOperator(
        task_id="load_nyc311",
        bash_command=(
            f"python {PROJECT_DIR}/ingestion/load_nyc311.py --mode incremental "
            "--start {{ macros.ds_add(ds, -1) }} --end {{ macros.ds_add(ds, 1) }}"
        ),
    )

    # Recent weather is preliminary and gets revised, so refresh the last few days.
    load_weather = BashOperator(
        task_id="load_weather",
        bash_command=(
            f"python {PROJECT_DIR}/ingestion/load_weather.py "
            "--start {{ macros.ds_add(ds, -3) }} --end {{ macros.ds_add(ds, 1) }}"
        ),
    )

    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=(
            f"cd {PROJECT_DIR}/dbt && "
            "dbt build --target-path /tmp/dbt-target --log-path /tmp/dbt-logs"
        ),
    )

    [load_nyc311, load_weather] >> dbt_build