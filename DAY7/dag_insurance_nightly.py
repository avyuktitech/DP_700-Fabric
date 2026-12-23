"""
Day 7 - DP-700 - Apache Airflow job in Microsoft Fabric
DAG: run the Fabric master pipeline nightly, then a notebook report step.

Setup (Fabric workspace > New item > Apache Airflow job):
  1. Create an Airflow connection for Fabric (see Microsoft Learn tutorial
     "Run a Fabric data pipeline and notebook using Apache Airflow DAGs").
     The plugin apache-airflow-microsoft-fabric-plugin is preinstalled.
  2. Replace the IDs below. Copy them from the item URL:
     .../groups/<WORKSPACE_ID>/pipelines/<PIPELINE_ID>
  3. Save this file in the Airflow job's dags folder; the DAG appears in the Airflow UI.
"""
from datetime import datetime, timedelta

from airflow import DAG
from apache_airflow_microsoft_fabric_plugin.operators.fabric import FabricRunItemOperator

WORKSPACE_ID = "<your-workspace-id>"
MASTER_PIPELINE_ID = "<PL_Master_Insurance-item-id>"
REPORT_NOTEBOOK_ID = "<NB02_Transform_Silver-item-id>"   # any notebook you want to run after
FABRIC_CONN_ID = "fabric_conn"                            # name of the Airflow connection

default_args = {
    "owner": "data-engineering",
    "retries": 2,                          # Airflow-level retry per task
    "retry_delay": timedelta(minutes=5),
}

with DAG(
    dag_id="insurance_nightly_batch",
    description="Nightly insurance batch: master pipeline, then follow-up notebook",
    start_date=datetime(2025, 12, 1),
    schedule="0 1 * * *",                  # 01:00 every night (UTC)
    catchup=False,
    default_args=default_args,
    tags=["dp700", "day7"],
) as dag:

    run_master = FabricRunItemOperator(
        task_id="run_master_pipeline",
        fabric_conn_id=FABRIC_CONN_ID,
        workspace_id=WORKSPACE_ID,
        item_id=MASTER_PIPELINE_ID,
        job_type="Pipeline",
        wait_for_termination=True,
        timeout=60 * 60 * 2,               # stop waiting after 2 hours
        check_interval=60,
    )

    run_notebook = FabricRunItemOperator(
        task_id="run_followup_notebook",
        fabric_conn_id=FABRIC_CONN_ID,
        workspace_id=WORKSPACE_ID,
        item_id=REPORT_NOTEBOOK_ID,
        job_type="RunNotebook",
        wait_for_termination=True,
        timeout=60 * 60,
        check_interval=30,
    )

    run_master >> run_notebook           # dependency: notebook only after the pipeline succeeds
