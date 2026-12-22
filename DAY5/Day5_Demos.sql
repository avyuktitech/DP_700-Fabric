/* =====================================================================
   DAY 5 - DATA ENGINEERING USING SQL & FABRIC DATA WAREHOUSE
   DEMOS (Sessions 1 and 2)   |   Target: Warehouse DW_Sales
   ---------------------------------------------------------------------
   HOW TO RUN
   1. Open the warehouse DW_Sales > New SQL query.
   2. Do NOT use %%tsql here (that is only for notebooks).
   3. Run ONE step at a time: select the block under a "STEP" heading
      and click Run. CREATE VIEW / CREATE PROCEDURE must run alone.
   4. The lakehouse used in the demos is ajaylakehouse2314 (same workspace),
      table dbo.[Query]. Replace the names if yours differ.
   ===================================================================== */


-- ### STEP A1 | Confirm the connection and the engine
-- > DB_NAME() returns the warehouse you are connected to; @@VERSION shows the engine build.
SELECT DB_NAME() AS current_warehouse,
       @@VERSION AS engine_version;


-- ### STEP A2 | List the objects in the warehouse
-- > INFORMATION_SCHEMA is the standard catalog. A new warehouse is empty, so this fills up as we build.
SELECT TABLE_SCHEMA, TABLE_NAME, TABLE_TYPE
FROM INFORMATION_SCHEMA.TABLES
ORDER BY TABLE_SCHEMA, TABLE_NAME;

SELECT name AS schema_name FROM sys.schemas ORDER BY name;


-- ### STEP A3 | Query the Lakehouse through its SQL analytics endpoint
-- > Every Lakehouse gets a read-only SQL analytics endpoint automatically. From the warehouse we read it with a 3-part name: lakehouse.schema.table.
-- > Prerequisite: the lakehouse is in the same workspace. If the name is not recognised, add it with "+ Warehouses" in the editor Explorer.
SELECT TOP 10 * FROM ajaylakehouse2314.dbo.[Query];

SELECT department_code, COUNT(*) AS visits, SUM(cost) AS total_cost
FROM ajaylakehouse2314.dbo.[Query]
GROUP BY department_code
ORDER BY department_code;


-- ### STEP A4 | The endpoint is READ-ONLY (instructor demo)
-- > Writes to Lakehouse tables go through Spark, pipelines or dataflows - not through T-SQL on the endpoint.
-- > Instructor only: uncomment ONE line to show the error. Never run it on data you need.
-- DELETE FROM ajaylakehouse2314.dbo.[Query] WHERE visit_id = 'V001';
SELECT 'Endpoint = read-only; Warehouse = read + write' AS key_message;


-- ### STEP B0 | Create a schema for the demos
-- > Schemas organise objects. CREATE SCHEMA must be first in its batch, so we wrap it in EXEC.
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'demo')
    EXEC('CREATE SCHEMA demo');


-- ### STEP B1 | Create and load a demo table (CTAS from VALUES)
-- > CTAS (CREATE TABLE AS SELECT) creates and fills a table in one statement. The data mirrors the lakehouse visits table, including its quality problems.
DROP TABLE IF EXISTS demo.visits;

CREATE TABLE demo.visits AS
SELECT CAST(visit_id AS VARCHAR(10))        AS visit_id,
       CAST(patient_id AS VARCHAR(10))      AS patient_id,
       CAST(visit_date AS DATE)             AS visit_date,
       CAST(department_code AS VARCHAR(10)) AS department_code,
       CAST(visit_type AS VARCHAR(5))       AS visit_type,
       CAST(cost AS DECIMAL(10,2))          AS cost
FROM (VALUES
  ('V001','P001','2026-12-01','CARD','OPD',1500),
  ('V002','P002','2026-12-01','orth','OPD',900),
  ('V003','P003','2026-12-02','NEUR','IPD',12000),
  ('V003','P003','2026-12-02','NEUR','IPD',12000),
  ('V004',NULL ,'2026-12-03','CARD','OPD',700),
  ('V005','P004','2026-12-03','card','IPD',8500),
  ('V006','P005','2026-12-04','ORTH','OPD',-100),
  ('V007','P001','2026-12-05','NEUR','OPD',1100),
  ('V008','P002','2026-12-06','ORTH','IPD',6400)
) AS v(visit_id, patient_id, visit_date, department_code, visit_type, cost);

SELECT * FROM demo.visits ORDER BY visit_id;


-- ### STEP B2 | SELECT, WHERE, ORDER BY, TOP
-- > Core T-SQL works as you know it. Fabric uses T-SQL syntax with a distributed engine underneath.
SELECT TOP 5 visit_id, department_code, cost
FROM demo.visits
WHERE visit_type = 'IPD' AND cost > 5000
ORDER BY cost DESC;


-- ### STEP B3 | Aggregates, GROUP BY and HAVING
SELECT UPPER(department_code) AS dept,
       COUNT(*)  AS visits,
       SUM(cost) AS total_cost,
       AVG(cost) AS avg_cost
FROM demo.visits
GROUP BY UPPER(department_code)
HAVING SUM(cost) > 1000
ORDER BY total_cost DESC;


-- ### STEP B4 | CASE, ISNULL and safe conversion
-- > Typical cleaning logic: flag bad rows instead of silently dropping them.
SELECT visit_id,
       ISNULL(patient_id, 'UNKNOWN') AS patient_id,
       UPPER(department_code)        AS dept,
       CASE WHEN cost < 0 THEN 'INVALID'
            WHEN cost >= 10000 THEN 'HIGH'
            ELSE 'NORMAL' END         AS cost_band
FROM demo.visits;


-- ### STEP B5 | Window functions: de-duplicate, running total, previous value
-- > ROW_NUMBER over a business key is the standard way to remove duplicates (V003 appears twice).
SELECT visit_id, visit_date, cost,
       ROW_NUMBER() OVER (PARTITION BY visit_id ORDER BY visit_date) AS rn,
       SUM(cost) OVER (ORDER BY visit_date, visit_id ROWS UNBOUNDED PRECEDING) AS running_cost,
       LAG(cost) OVER (ORDER BY visit_date, visit_id) AS previous_cost
FROM demo.visits
ORDER BY visit_date, visit_id;


-- ### STEP B6 | Common table expression (CTE)
-- > Non-recursive CTEs are supported. Recursive CTEs are not, so generate sequences with a numbers table instead.
WITH dedup AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY visit_id ORDER BY visit_date) AS rn
    FROM demo.visits
)
SELECT UPPER(department_code) AS dept, COUNT(*) AS unique_visits
FROM dedup
WHERE rn = 1
GROUP BY UPPER(department_code);


-- ### STEP B7 | Date functions
SELECT visit_date,
       DATENAME(WEEKDAY, visit_date)        AS day_name,
       DATEPART(MONTH, visit_date)          AS month_no,
       DATEADD(DAY, 30, visit_date)         AS due_date,
       DATEDIFF(DAY, visit_date, '2026-12-31') AS days_to_year_end,
       EOMONTH(visit_date)                  AS month_end
FROM demo.visits
WHERE visit_id IN ('V001','V008');


-- ### STEP C1 | Star vs snowflake: build both shapes
-- > STAR: one flat dimension per business concept (fewer joins, faster, easier for BI).
-- > SNOWFLAKE: the dimension is normalised into sub-dimensions (less redundancy, more joins).
DROP TABLE IF EXISTS demo.dim_product_star;
DROP TABLE IF EXISTS demo.dim_product_snow;
DROP TABLE IF EXISTS demo.dim_category;
DROP TABLE IF EXISTS demo.fact_orders;

CREATE TABLE demo.dim_category (
    category_key  INT NOT NULL,
    category_name VARCHAR(30) NOT NULL
);
INSERT INTO demo.dim_category VALUES (1,'Stationery'),(2,'Electronics');

CREATE TABLE demo.dim_product_snow (
    product_key  INT NOT NULL,
    product_name VARCHAR(40) NOT NULL,
    category_key INT NOT NULL
);
INSERT INTO demo.dim_product_snow VALUES (1,'Notebook',1),(2,'Gel Pen',1),(3,'Desk Lamp',2);

CREATE TABLE demo.dim_product_star (
    product_key   INT NOT NULL,
    product_name  VARCHAR(40) NOT NULL,
    category_name VARCHAR(30) NOT NULL
);
INSERT INTO demo.dim_product_star VALUES (1,'Notebook','Stationery'),(2,'Gel Pen','Stationery'),(3,'Desk Lamp','Electronics');

CREATE TABLE demo.fact_orders (
    order_id    INT NOT NULL,
    product_key INT NOT NULL,
    quantity    INT NOT NULL,
    amount      DECIMAL(10,2) NOT NULL
);
INSERT INTO demo.fact_orders VALUES (1,1,10,600),(2,2,5,600),(3,3,2,1700),(4,1,4,240);


-- ### STEP C2 | Same question, two shapes
-- > Compare the number of joins. Same answer, the star needs one join fewer.
-- Star: fact -> product
SELECT p.category_name, SUM(f.amount) AS sales
FROM demo.fact_orders f
JOIN demo.dim_product_star p ON p.product_key = f.product_key
GROUP BY p.category_name;

-- Snowflake: fact -> product -> category
SELECT c.category_name, SUM(f.amount) AS sales
FROM demo.fact_orders f
JOIN demo.dim_product_snow p ON p.product_key = f.product_key
JOIN demo.dim_category c     ON c.category_key = p.category_key
GROUP BY c.category_name;


-- ### STEP D1 | CTAS: build a cleaned table
-- > CTAS is the workhorse of Fabric warehouse ELT: read, transform, write a new table in one set-based statement.
DROP TABLE IF EXISTS demo.visits_clean;

CREATE TABLE demo.visits_clean AS
SELECT visit_id, patient_id, visit_date,
       UPPER(department_code) AS department_code,
       visit_type, cost
FROM (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY visit_id ORDER BY visit_date) AS rn
    FROM demo.visits
) q
WHERE rn = 1 AND patient_id IS NOT NULL AND cost >= 0;

SELECT * FROM demo.visits_clean ORDER BY visit_id;


-- ### STEP D2 | INSERT ... SELECT into an existing table
-- > Use it when the target table already exists (for example, appending a new batch to a fact table).
DROP TABLE IF EXISTS demo.visits_archive;

CREATE TABLE demo.visits_archive (
    visit_id        VARCHAR(10) NOT NULL,
    visit_date      DATE        NOT NULL,
    department_code VARCHAR(10) NULL,
    cost            DECIMAL(10,2) NULL
);

INSERT INTO demo.visits_archive (visit_id, visit_date, department_code, cost)
SELECT visit_id, visit_date, department_code, cost
FROM demo.visits_clean
WHERE visit_date < '2026-12-04';

SELECT COUNT(*) AS archived_rows FROM demo.visits_archive;


-- ### STEP D3 | COPY INTO: load files into a table (template)
-- > COPY INTO is the high-throughput loader for CSV/Parquet files. Run it only after replacing the URL with a real file.
-- > Get the path in the Lakehouse: Files > right-click a file > Copy ABFS path (or copy the OneLake URL).
-- > Instructor note: the target table must exist first and the columns must match the file.
/*
CREATE TABLE demo.visits_raw (
    visit_id VARCHAR(10), patient_id VARCHAR(10), visit_date DATE,
    department_code VARCHAR(10), visit_type VARCHAR(5), cost DECIMAL(10,2)
);

COPY INTO demo.visits_raw
FROM 'https://onelake.dfs.fabric.microsoft.com/<workspaceId>/<lakehouseId>/Files/landing/visits.csv'
WITH (FILE_TYPE = 'CSV', FIRSTROW = 2);
*/
SELECT 'Replace the URL in the commented block to run COPY INTO' AS note;


-- ### STEP D4 | UPDATE / DELETE inside a transaction
-- > The warehouse is fully transactional (snapshot isolation). Test a change, check it, then ROLLBACK or COMMIT.
BEGIN TRANSACTION;

UPDATE demo.visits_clean
SET cost = cost * 1.10
WHERE department_code = 'CARD';

SELECT visit_id, department_code, cost FROM demo.visits_clean WHERE department_code = 'CARD';

ROLLBACK TRANSACTION;   -- change to COMMIT TRANSACTION to keep the update

SELECT visit_id, department_code, cost FROM demo.visits_clean WHERE department_code = 'CARD';


-- ### STEP D5 | Cross-database query: warehouse table + lakehouse table
-- > Three-part names let one query join warehouse data with lakehouse data in the same workspace.
SELECT w.visit_id,
       w.department_code,
       w.cost AS warehouse_cost,
       l.cost AS lakehouse_cost
FROM demo.visits_clean w
JOIN ajaylakehouse2314.dbo.[Query] l ON l.visit_id = w.visit_id
ORDER BY w.visit_id;


-- ### STEP E1 | Create a view
-- > A view stores a query, not data. Use views to give analysts a simple, governed surface. Run this step ALONE.
DROP VIEW IF EXISTS demo.vw_dept_cost;


-- ### STEP E1b | Create the view (run alone)
CREATE VIEW demo.vw_dept_cost AS
SELECT department_code,
       visit_type,
       COUNT(*)  AS visits,
       SUM(cost) AS total_cost
FROM demo.visits_clean
GROUP BY department_code, visit_type;


-- ### STEP E2 | Query the view
SELECT * FROM demo.vw_dept_cost ORDER BY department_code, visit_type;


-- ### STEP E3 | Create a stored procedure with a parameter
-- > Stored procedures package logic with parameters. Run the DROP first, then the CREATE on its own.
DROP PROCEDURE IF EXISTS demo.usp_dept_cost;


-- ### STEP E3b | Create the procedure (run alone)
CREATE PROCEDURE demo.usp_dept_cost
    @dept VARCHAR(10)
AS
BEGIN
    SELECT department_code, visit_type, visits, total_cost
    FROM demo.vw_dept_cost
    WHERE department_code = UPPER(@dept);
END;


-- ### STEP E4 | Execute the procedure
EXEC demo.usp_dept_cost @dept = 'card';


-- ### STEP E5 | Procedure with TRY/CATCH and a transaction (reload pattern)
-- > Pattern for every load procedure: transaction, TRY/CATCH, rollback on error. Run alone.
DROP PROCEDURE IF EXISTS demo.usp_reload_visits_clean;


-- ### STEP E5b | Create the reload procedure (run alone)
CREATE PROCEDURE demo.usp_reload_visits_clean
AS
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE demo.visits_clean;

        INSERT INTO demo.visits_clean (visit_id, patient_id, visit_date, department_code, visit_type, cost)
        SELECT visit_id, patient_id, visit_date, UPPER(department_code), visit_type, cost
        FROM (
            SELECT *, ROW_NUMBER() OVER (PARTITION BY visit_id ORDER BY visit_date) AS rn
            FROM demo.visits
        ) q
        WHERE rn = 1 AND patient_id IS NOT NULL AND cost >= 0;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;


-- ### STEP E6 | Run the reload and check
EXEC demo.usp_reload_visits_clean;
SELECT COUNT(*) AS rows_after_reload FROM demo.visits_clean;


-- ### STEP F1 | Query optimisation: statistics
-- > The optimiser relies on statistics. Fabric creates them automatically, but after big loads refresh them manually.
CREATE STATISTICS st_visits_dept ON demo.visits_clean (department_code);
UPDATE STATISTICS demo.visits_clean;


-- ### STEP F2 | Label a query so you can find it later
-- > OPTION (LABEL = ...) tags a statement. Query Insights then lets you find it by label.
SELECT department_code, SUM(cost) AS total_cost
FROM demo.visits_clean
GROUP BY department_code
OPTION (LABEL = 'day5_demo_dept_cost');


-- ### STEP F3 | Look at Query Insights
-- > queryinsights.* views record what ran, how long it took and how many rows. Allow a few minutes for new queries to appear.
SELECT TOP 20 start_time, status, total_elapsed_time_ms, row_count, label, command
FROM queryinsights.exec_requests_history
ORDER BY start_time DESC;

SELECT TOP 10 * FROM queryinsights.long_running_queries;
SELECT TOP 10 * FROM queryinsights.frequently_run_queries;


-- ### STEP F4 | Good vs bad query patterns
-- > 1) Select only the columns you need (the engine is columnar).
-- > 2) Do not wrap a column in a function inside WHERE. Use a range so the engine can skip data.
-- > 3) Filter and aggregate early; join smaller sets.
-- > 4) Use the smallest suitable data types (avoid VARCHAR(8000) for everything).

-- Bad: function on the column, SELECT *
SELECT * FROM demo.visits_clean WHERE YEAR(visit_date) = 2026 AND MONTH(visit_date) = 12;

-- Better: range predicate, only the needed columns
SELECT visit_id, department_code, cost
FROM demo.visits_clean
WHERE visit_date >= '2026-12-01' AND visit_date < '2027-01-01';


-- ### STEP G1 | Clean up the demo objects (optional)
-- > Run at the end of the session to leave the warehouse tidy.
DROP VIEW IF EXISTS demo.vw_dept_cost;
DROP PROCEDURE IF EXISTS demo.usp_dept_cost;
DROP PROCEDURE IF EXISTS demo.usp_reload_visits_clean;
DROP TABLE IF EXISTS demo.fact_orders;
DROP TABLE IF EXISTS demo.dim_product_star;
DROP TABLE IF EXISTS demo.dim_product_snow;
DROP TABLE IF EXISTS demo.dim_category;
DROP TABLE IF EXISTS demo.visits_archive;
DROP TABLE IF EXISTS demo.visits_clean;
DROP TABLE IF EXISTS demo.visits;
