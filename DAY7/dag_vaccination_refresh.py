"""
Day 7 - DP-700 - Mini project 3 - Apache Airflow job in Microsoft Fabric
DAG: weekly population refresh -> recompute gold -> load warehouse.

Setup (Fabric workspace > New item > Apache Airflow job):
  1. Create the Fabric connection in Airflow (Microsoft Learn tutorial:
     "Run a Fabric data pipeline and notebook using Apache Airflow DAGs").
     The plugin apache-airflow-microsoft-fabric-plugin is preinstalled.
  2. Replace the IDs below (copy from each item's URL).
  3. PL_MP_Load_WH = a small pipeline with ONE Stored procedure activity
     calling dbo.usp_Load_Coverage (see the guide, Mini project 3).
"""
from datetime import datetime, timedelta

from airflow import DAG
from apache_airflow_microsoft_fabric_plugin.operators.fabric import FabricRunItemOperator

WORKSPACE_ID       = "<workspace-id>"
NB_POPULATION_ID   = "<MP01_Ingest_Population-item-id>"
NB_GOLD_ID         = "<MP03_Build_Gold_Coverage-item-id>"
PL_LOAD_WH_ID      = "<PL_MP_Load_WH-item-id>"
FABRIC_CONN_ID     = "fabric_conn"

default_args = {
    "owner": "data-engineering",
    "retries": 2,                              # retry each task twice
    "retry_delay": timedelta(minutes=5),
    "execution_timeout": timedelta(hours=1),   # timeout per task attempt
}

with DAG(
    dag_id="vaccination_population_refresh",
    description="Weekly: ingest population -> recompute coverage -> load warehouse",
    start_date=datetime(2025, 1, 1),
    schedule="30 2 * * 1",                     # Mondays 02:30 UTC
    catchup=False,
    max_active_runs=1,                         # never two refreshes at the same time
    default_args=default_args,
    tags=["dp700", "day7", "mini-project-3"],
) as dag:

    ingest_population = FabricRunItemOperator(
        task_id="ingest_population",
        fabric_conn_id=FABRIC_CONN_ID, workspace_id=WORKSPACE_ID,
        item_id=NB_POPULATION_ID, job_type="RunNotebook",
        wait_for_termination=True, timeout=60 * 30, check_interval=30,
    )

    recompute_gold = FabricRunItemOperator(
        task_id="recompute_gold",
        fabric_conn_id=FABRIC_CONN_ID, workspace_id=WORKSPACE_ID,
        item_id=NB_GOLD_ID, job_type="RunNotebook",
        wait_for_termination=True, timeout=60 * 45, check_interval=30,
    )

    load_warehouse = FabricRunItemOperator(
        task_id="load_warehouse",
        fabric_conn_id=FABRIC_CONN_ID, workspace_id=WORKSPACE_ID,
        item_id=PL_LOAD_WH_ID, job_type="Pipeline",
        wait_for_termination=True, timeout=60 * 30, check_interval=30,
    )

    # Dependency chain. If recompute_gold fails, clearing it in the Airflow UI
    # re-runs it and load_warehouse only - ingest_population is not repeated.
    ingest_population >> recompute_gold >> load_warehouse
