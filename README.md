# DP-700 Microsoft Fabric Data Engineering


Welcome to the **DP-700 Microsoft Fabric Data Engineering** repository.

This repository contains structured training materials, hands-on labs, practical exercises, real-world case studies, mini projects and migration scenarios designed to help learners develop practical Microsoft Fabric Data Engineering skills and prepare for the Microsoft DP-700 certification exam.

---

## Course Overview

| Particulars | Details |
|---|---|
| Course | DP-700 – Microsoft Fabric Data Engineering |
| Duration | 12 Days |
| Daily Training | 4 Hours |
| Total Duration | 48 Hours |
| Learning Approach | Conceptual Learning + Hands-on Labs + Real-world Projects |
| Certification Focus | Microsoft DP-700 |
| Platform | Microsoft Fabric |

---

## Microsoft Fabric – Enterprise Architecture Block Diagram

The following architecture illustrates how Microsoft Fabric integrates data ingestion, storage, transformation, analytics, real-time intelligence, governance and reporting into a unified data platform.

```mermaid
flowchart TB
    subgraph SRC["1. SOURCE SYSTEMS"]
        A["Azure SQL / SQL Server"]
        B["Azure Data Lake / ADLS Gen2"]
        C["CSV / JSON / Parquet Files"]
        D["REST APIs / SaaS Applications"]
        E["ERP / CRM / Business Applications"]
        F["Streaming Events / IoT Devices"]
    end

    subgraph ING["2. DATA INGESTION"]
        G["Fabric Data Factory"]
        H["Data Pipelines"]
        I["Dataflows Gen2"]
        J["Eventstream"]
    end

    subgraph STORAGE["3. UNIFIED STORAGE - ONELAKE"]
        K["OneLake"]
        L["Lakehouse"]
        M["Warehouse"]
        N["Eventhouse"]
    end

    subgraph PROCESS["4. DATA ENGINEERING & PROCESSING"]
        O["Bronze Layer"]
        P["Silver Layer"]
        Q["Gold Layer"]
        R["PySpark / Spark SQL"]
        S["T-SQL / CTAS / Stored Procedures"]
        T["KQL Analytics"]
    end

    subgraph CONSUME["5. ANALYTICS & CONSUMPTION"]
        U["Semantic Models"]
        V["Power BI Dashboards"]
        W["SQL Analytics Endpoint"]
        X["Real-Time Dashboards"]
    end

    subgraph GOV["6. GOVERNANCE & OPERATIONS"]
        Y["Microsoft Purview / Fabric Governance"]
        Z["Security / Access Control"]
        AA["Monitoring / Query Insights"]
        AB["Deployment Pipelines / Git Integration"]
    end

    SRC --> ING
    G --> H
    G --> I
    F --> J

    H --> K
    I --> K
    J --> N

    K --> L
    K --> M

    L --> O --> P --> Q
    O --> R
    P --> R
    Q --> R
    M --> S
    N --> T

    Q --> U
    M --> U
    L --> W
    U --> V
    T --> X
    W --> V

    GOV -.-> STORAGE
    GOV -.-> PROCESS
    GOV -.-> CONSUME

    classDef source fill:#E8F1FB,stroke:#2874A6,color:#172B4D
    classDef ingestion fill:#E8F8F5,stroke:#148F77,color:#145A4A
    classDef storage fill:#FFF3DB,stroke:#D68910,color:#784212
    classDef processing fill:#F4ECF7,stroke:#884EA0,color:#512E5F
    classDef consumption fill:#E9F7EF,stroke:#239B56,color:#145A32
    classDef governance fill:#FDEDEC,stroke:#C0392B,color:#78281F

    class A,B,C,D,E,F source
    class G,H,I,J ingestion
    class K,L,M,N storage
    class O,P,Q,R,S,T processing
    class U,V,W,X consumption
    class Y,Z,AA,AB governance
```

### Architecture Components

| Layer | Microsoft Fabric Components | Purpose |
|---|---|---|
| Source | Azure SQL, ADLS, APIs, ERP, CSV, JSON | Source data systems |
| Ingestion | Data Factory, Pipelines, Dataflows Gen2, Eventstream | Ingest data |
| Storage | OneLake, Lakehouse, Warehouse, Eventhouse | Store and organise data |
| Processing | PySpark, Spark SQL, T-SQL, KQL | Transform and analyse data |
| Consumption | Semantic Models, Power BI, SQL Analytics Endpoint | Reporting and analytics |
| Governance | Purview, Security, Monitoring, Git | Secure and manage data |

---

## End-to-End Data Flow – Wiring Diagram

This wiring diagram illustrates how data flows through the Microsoft Fabric platform, from source ingestion to business reporting.

```mermaid
flowchart LR
    A["Source Systems<br/>SQL / ERP / Files / APIs"]

    B["Fabric Data Factory<br/>Pipelines / Dataflows Gen2"]

    C["OneLake<br/>Landing / Raw Files"]

    D["Lakehouse<br/>Bronze"]

    E["Lakehouse<br/>Silver"]

    F["Lakehouse<br/>Gold"]

    G["Fabric Warehouse<br/>Fact & Dimension Tables"]

    H["Semantic Model"]

    I["Power BI<br/>Reports & Dashboards"]

    J["Monitoring<br/>Logs & Query Insights"]

    A --> B
    B --> C
    C --> D
    D --> E
    E --> F
    F --> G
    G --> H
    H --> I

    B -.-> J
    D -.-> J
    E -.-> J
    G -.-> J

    K["Governance & Security<br/>Access / Lineage / Policies"]

    K -.-> B
    K -.-> C
    K -.-> D
    K -.-> E
    K -.-> F
    K -.-> G
    K -.-> H
```

### Wiring Diagram – Step-by-Step Explanation

| Step | Component | Activity |
|---|---|---|
| 1 | Source Systems | Collect data from SQL, ERP, APIs and files |
| 2 | Data Factory | Ingest data using pipelines and Dataflows Gen2 |
| 3 | OneLake | Store incoming data |
| 4 | Bronze Lakehouse | Store raw ingested data |
| 5 | Silver Lakehouse | Clean, validate and transform data |
| 6 | Gold Lakehouse | Prepare business-ready datasets |
| 7 | Fabric Warehouse | Build fact and dimension tables |
| 8 | Semantic Model | Define business relationships and measures |
| 9 | Power BI | Create dashboards and reports |
| 10 | Monitoring & Governance | Monitor workloads and control access |

**Note:** This represents a typical enterprise architecture. Actual implementations may use direct Lakehouse-to-Power BI connections, Warehouse-first designs, or separate real-time processing paths depending on business requirements.

---

## Course Outline at a Glance

| Day | Focus | Modules / Projects | Industry Case Study | Hours |
|---|---|---|---|---:|
| Day 1 | Fabric Architecture, OneLake & Ingestion Foundations | Module 1, Module 2 (Part 1) | Retail Platform Consolidation | 4 |
| Day 2 | Fabric Data Factory: Dataflows Gen2, Parameters & Incremental Load | Module 2 (Part 2) + Mini Project 1 | ERP Incremental Load Design | 4 |
| Day 3 | Lakehouse Architecture & Medallion Design | Module 3 | Healthcare: Shortcuts vs Copy | 4 |
| Day 4 | Data Transformation Using PySpark | Module 4 + Mini Project 2 | Manufacturing IoT Data Quality | 4 |
| Day 5 | Data Engineering Using SQL & Fabric Data Warehouse | Module 5 | Banking Star Schema with SCD Type 2 | 4 |
| Day 6 | Real-Time Intelligence | Module 6 + Mini Project 3 | Logistics Live Delivery Tracking | 4 |
| Day 7 | Data Pipeline Orchestration | Module 7 | Insurance Nightly Batch with Dependencies | 4 |
| Day 8 | Security, Governance & Lifecycle Management | Module 8 + Mini Project 4 | Pharma Regulated Data Platform | 4 |
| Day 9 | Monitoring & Performance Optimisation | Module 9 | Telecom SLA Miss and Capacity Throttling | 4 |
| Day 10 | End-to-End Capstone & DP-700 Preparation | Module 10 | E-commerce Enterprise Data Platform | 4 |
| Day 11 | Migration Strategy & ADF to Fabric Data Factory | Module 11 + Migration Project 1 | ERP Pipelines Migration (25 ADF Pipelines) | 4 |
| Day 12 | Azure Synapse Analytics to Microsoft Fabric | Module 12 + Migration Projects 2–4 | Finance Warehouse & Spark Modernisation | 4 |

**Total Training Duration: 48 Hours (12 Days × 4 Hours)**

---

## Practical Projects & Learning Deliverables

### 1. Mini Projects

| Project | Focus Area |
|---|---|
| Mini Project 1 | Retail Sales Ingestion Hub |
| Mini Project 2 | Manufacturing IoT Data Transformation |
| Mini Project 3 | Real-Time Logistics Tracking |
| Mini Project 4 | Pharma Data Governance & Security |

### 2. End-to-End Capstone Project

**E-commerce Enterprise Data Platform**

Build an end-to-end enterprise data engineering solution using Microsoft Fabric.

Key learning areas:

- Multi-source data ingestion.
- Data pipeline development and orchestration.
- Lakehouse and Medallion architecture.
- PySpark transformations.
- SQL-based analytics.
- Data quality and validation.
- Security and governance.
- Monitoring and optimisation.

### 3. Migration Projects

| Project | Migration Focus |
|---|---|
| Migration Project 1 | Azure Data Factory to Fabric Data Factory – ERP pipelines migration (25 pipelines) |
| Migration Project 2 | Azure Synapse Data Warehouse to Fabric Warehouse |
| Migration Project 3 | Azure Synapse Spark workloads to Fabric Spark |
| Migration Project 4 | Finance data platform modernisation using Microsoft Fabric |

---

## Industry Case Studies

The course incorporates 12 practical industry scenarios:

1. Retail – Enterprise data platform consolidation.
2. ERP – Incremental data loading strategy.
3. Healthcare – OneLake shortcuts vs data copying.
4. Manufacturing – IoT data quality and transformation.
5. Banking – Star schema and Slowly Changing Dimension Type 2.
6. Logistics – Real-time delivery tracking.
7. Insurance – Nightly batch processing and dependencies.
8. Pharmaceuticals – Regulated data security and governance.
9. Telecommunications – SLA monitoring and capacity throttling.
10. E-commerce – Enterprise data platform capstone.
11. ERP – Migration of 25 Azure Data Factory pipelines.
12. Finance – Warehouse and Spark modernisation.

---

## Repository Structure

```text
DP_700-Fabric/
│
├── README.md
├── companies.csv
│
├── DAY1/
├── DAY2/
├── DAY3/
├── DAY4/
├── DAY5/
├── DAY6/
├── DAY7/
├── DAY8/
├── DAY9/
├── DAY10/
│
├── DASHBOARD/
│
├── Mini-Project1/
├── Mini-Project2/
├── Mini-Project3/
│
├── Capstone-Project1/
│
├── MCQ_1/
└── MCQ_2/
```

**Note:** The repository structure represents the currently organised training folders. Additional materials, projects and supporting files may be added as the repository grows.

---

## Technologies Covered

### Microsoft Fabric

- Microsoft Fabric Platform
- OneLake
- Fabric Lakehouse
- Delta Lake
- Fabric Data Factory
- Dataflows Gen2
- Fabric Data Warehouse
- Real-Time Intelligence
- Eventstream
- Eventhouse
- KQL

### Data Engineering & Analytics

- Apache Spark
- PySpark
- Spark SQL
- T-SQL
- SQL Analytics Endpoint
- CTAS
- COPY INTO
- Stored Procedures
- Views
- Dimensional Modelling
- Star and Snowflake Schemas
- Slowly Changing Dimensions

### Azure & Governance

- Azure Data Factory
- Azure Synapse Analytics
- Microsoft Purview and Fabric governance capabilities
- Security and Access Management
- Git Integration and Deployment Pipelines

---

## Learning Outcomes

By the end of this training, participants will be able to:

1. Design and implement Microsoft Fabric data engineering solutions.
2. Build reusable and parameterised data pipelines.
3. Implement incremental data ingestion patterns.
4. Develop Bronze, Silver and Gold Lakehouse architectures.
5. Perform data transformations using PySpark and SQL.
6. Design enterprise data warehouses.
7. Implement real-time data processing solutions.
8. Apply security, governance and lifecycle management.
9. Monitor and optimise Fabric workloads.
10. Plan and execute Azure Data Factory and Synapse migration scenarios.
11. Develop end-to-end enterprise data engineering projects.

---

## Repository Navigation

Explore the repository folders to access daily training materials, practical exercises, source code, project files and case studies.

| Repository Folder | Description |
|---|---|
| DAY1 | Fabric Architecture & Ingestion |
| DAY2 | Fabric Data Factory |
| DAY3 | Lakehouse & Medallion Architecture |
| DAY4 | PySpark Transformations |
| DAY5 | SQL & Fabric Warehouse |
| DAY6 | Real-Time Intelligence |
| DAY7 | Pipeline Orchestration |
| DAY8 | Security & Governance |
| DAY9 | Monitoring & Optimisation |
| DAY10 | End-to-End Capstone |
| DAY11 | ADF to Fabric Migration |
| DAY12 | Synapse to Fabric Migration |
| DASHBOARD | Dashboard and reporting materials |
| Mini-Project1–3 | Hands-on mini projects |
| Capstone-Project1 | End-to-end capstone |
| MCQ_1–2 | Assessment and practice questions |

---

## About Us

We focus on technology training, IT consulting, cloud solutions and practical enterprise technology enablement.

Our approach combines industry-relevant learning, hands-on implementation and real-world business scenarios to help professionals build practical technical expertise.

**Happy Learning & Happy Building!**

© AVYUKTI-TECH | DP-700 Microsoft Fabric Data Engineering Training

**Invent the Future.**
