/* =====================================================================
   DAY 5 - LAB 1: CREATE A FABRIC DATA WAREHOUSE
   Target: Warehouse DW_Sales
   Run one STEP at a time (select the block, click Run).
   ===================================================================== */


-- ### STEP 1 | Verify you are in the right warehouse
-- > Expected: current_warehouse = DW_Sales.
SELECT DB_NAME() AS current_warehouse, @@VERSION AS engine_version;


-- ### STEP 2 | Check the warehouse is empty
-- > A new warehouse has no user tables yet. The query returns 0 rows (or only objects you already created).
SELECT TABLE_SCHEMA, TABLE_NAME, TABLE_TYPE
FROM INFORMATION_SCHEMA.TABLES
ORDER BY TABLE_SCHEMA, TABLE_NAME;


-- ### STEP 3 | Create the staging schema
-- > We keep raw/staging data in stg and the star schema in dbo. CREATE SCHEMA must be first in its batch, hence EXEC.
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'stg')
    EXEC('CREATE SCHEMA stg');

SELECT name AS schema_name FROM sys.schemas WHERE name IN ('dbo','stg');


-- ### STEP 4 | Create a load-log table
-- > Every ETL procedure in Lab 3 will write one row here, so we can audit loads.
DROP TABLE IF EXISTS dbo.etl_log;

CREATE TABLE dbo.etl_log (
    log_time      DATETIME2(6)  NOT NULL,
    proc_name     VARCHAR(100)  NOT NULL,
    rows_loaded   INT           NULL,
    message       VARCHAR(200)  NULL
);


-- ### STEP 5 | Insert and read a test row
INSERT INTO dbo.etl_log (log_time, proc_name, rows_loaded, message)
VALUES (GETDATE(), 'Lab1_manual_test', 0, 'Warehouse created and writable');

SELECT * FROM dbo.etl_log;


-- ### STEP 6 | Explore the catalog with system views
-- > sys.tables / sys.columns show tables and column data types. Note the data types Fabric stores.
SELECT s.name AS schema_name, t.name AS table_name, t.create_date
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
ORDER BY s.name, t.name;

SELECT c.name AS column_name, ty.name AS data_type, c.max_length, c.is_nullable
FROM sys.columns c
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('dbo.etl_log');


-- ### STEP 7 | Read the Lakehouse from the warehouse (SQL analytics endpoint)
-- > Replace ajaylakehouse2314 / [Query] with your own lakehouse and table if needed.
SELECT TOP 10 * FROM ajaylakehouse2314.dbo.[Query];
