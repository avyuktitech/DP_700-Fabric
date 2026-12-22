/* =====================================================================
   DAY 5 - LAB 3: SQL TRANSFORMATIONS WITH STORED PROCEDURES AND VIEWS
   Target: Warehouse DW_Sales  (complete Labs 1 and 2 first)
   Run one STEP at a time. Every CREATE VIEW / CREATE PROCEDURE runs ALONE.
   ===================================================================== */


-- ### STEP 1 | View: sales by month
-- > Views give analysts a simple, reusable surface over the star schema. Run the DROP first, then the CREATE (STEP 1b).
DROP VIEW IF EXISTS dbo.vw_SalesByMonth;


-- ### STEP 1b | Create vw_SalesByMonth (run alone)
CREATE VIEW dbo.vw_SalesByMonth AS
SELECT d.YearNumber,
       d.MonthNumber,
       d.MonthName,
       COUNT(DISTINCT f.SalesOrderID) AS Orders,
       SUM(f.Quantity)                AS Units,
       SUM(f.SalesAmount)             AS SalesAmount
FROM dbo.FactSales f
JOIN dbo.DimDate d ON d.DateKey = f.DateKey
GROUP BY d.YearNumber, d.MonthNumber, d.MonthName;


-- ### STEP 2 | View: sales by category
DROP VIEW IF EXISTS dbo.vw_SalesByCategory;


-- ### STEP 2b | Create vw_SalesByCategory (run alone)
CREATE VIEW dbo.vw_SalesByCategory AS
SELECT p.Category,
       p.SubCategory,
       SUM(f.Quantity)    AS Units,
       SUM(f.SalesAmount) AS SalesAmount
FROM dbo.FactSales f
JOIN dbo.DimProduct p ON p.ProductKey = f.ProductKey
GROUP BY p.Category, p.SubCategory;


-- ### STEP 3 | View: customer ranking
DROP VIEW IF EXISTS dbo.vw_CustomerRanking;


-- ### STEP 3b | Create vw_CustomerRanking (run alone)
CREATE VIEW dbo.vw_CustomerRanking AS
SELECT c.CustomerID,
       c.CustomerName,
       c.Region,
       SUM(f.SalesAmount) AS SalesAmount,
       RANK() OVER (ORDER BY SUM(f.SalesAmount) DESC) AS SalesRank
FROM dbo.FactSales f
JOIN dbo.DimCustomer c ON c.CustomerKey = f.CustomerKey
GROUP BY c.CustomerID, c.CustomerName, c.Region;


-- ### STEP 4 | Test the views
-- > Expected: category totals Stationery 49800, Electronics 24950, Furniture 26100.
SELECT * FROM dbo.vw_SalesByMonth    ORDER BY YearNumber, MonthNumber;
SELECT Category, SUM(SalesAmount) AS SalesAmount FROM dbo.vw_SalesByCategory GROUP BY Category ORDER BY Category;
SELECT TOP 3 * FROM dbo.vw_CustomerRanking ORDER BY SalesRank;


-- ### STEP 5 | Stored procedure: incremental fact load
-- > Loads only NEW order lines (not already in FactSales), inside a transaction, and logs the result. Run the DROP first, then STEP 5b.
DROP PROCEDURE IF EXISTS dbo.usp_LoadFactSales;


-- ### STEP 5b | Create usp_LoadFactSales (run alone)
CREATE PROCEDURE dbo.usp_LoadFactSales
AS
BEGIN
    DECLARE @before INT, @after INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        SET @before = (SELECT COUNT(*) FROM dbo.FactSales);

        INSERT INTO dbo.FactSales
              (SalesOrderID, OrderLine, DateKey, CustomerKey, ProductKey, Quantity, UnitPrice, DiscountAmount, SalesAmount)
        SELECT s.OrderID,
               s.OrderLine,
               YEAR(s.OrderDate) * 10000 + MONTH(s.OrderDate) * 100 + DAY(s.OrderDate),
               c.CustomerKey,
               p.ProductKey,
               s.Quantity,
               s.UnitPrice,
               s.Discount,
               s.Quantity * s.UnitPrice - s.Discount
        FROM stg.sales_raw s
        JOIN dbo.DimCustomer c ON c.CustomerID = s.CustomerID
        JOIN dbo.DimProduct  p ON p.ProductID  = s.ProductID
        WHERE NOT EXISTS (SELECT 1 FROM dbo.FactSales f
                          WHERE f.SalesOrderID = s.OrderID AND f.OrderLine = s.OrderLine);

        SET @after = (SELECT COUNT(*) FROM dbo.FactSales);

        INSERT INTO dbo.etl_log (log_time, proc_name, rows_loaded, message)
        VALUES (GETDATE(), 'usp_LoadFactSales', @after - @before, 'Incremental load OK');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;


-- ### STEP 6 | Test the incremental load
-- > Run the proc once with no new data (0 rows loaded), then add two new order lines and run it again (2 rows loaded).
EXEC dbo.usp_LoadFactSales;
SELECT TOP 1 * FROM dbo.etl_log ORDER BY log_time DESC;      -- rows_loaded = 0

INSERT INTO stg.sales_raw VALUES
 ('SO1009',1,'2025-05-03','CU003','P003',8,850.00,0),
 ('SO1010',1,'2025-05-20','CU005','P005',1,4500.00,0);

EXEC dbo.usp_LoadFactSales;
SELECT TOP 1 * FROM dbo.etl_log ORDER BY log_time DESC;      -- rows_loaded = 2

SELECT COUNT(*) AS fact_rows, SUM(SalesAmount) AS total_sales FROM dbo.FactSales;
-- Expected: fact_rows = 12, total_sales = 112150.00


-- ### STEP 7 | Stored procedure with optional parameters
-- > NULL parameters mean "no filter". Run the DROP first, then STEP 7b.
DROP PROCEDURE IF EXISTS dbo.usp_SalesByRegion;


-- ### STEP 7b | Create usp_SalesByRegion (run alone)
CREATE PROCEDURE dbo.usp_SalesByRegion
    @Year   INT         = NULL,
    @Region VARCHAR(20) = NULL
AS
BEGIN
    SELECT c.Region,
           d.MonthNumber,
           d.MonthName,
           SUM(f.SalesAmount) AS SalesAmount
    FROM dbo.FactSales f
    JOIN dbo.DimCustomer c ON c.CustomerKey = f.CustomerKey
    JOIN dbo.DimDate     d ON d.DateKey     = f.DateKey
    WHERE (@Year   IS NULL OR d.YearNumber = @Year)
      AND (@Region IS NULL OR c.Region     = @Region)
    GROUP BY c.Region, d.MonthNumber, d.MonthName
    ORDER BY c.Region, d.MonthNumber;
END;


-- ### STEP 8 | Execute with different parameters
EXEC dbo.usp_SalesByRegion;
EXEC dbo.usp_SalesByRegion @Year = 2025, @Region = 'South';


-- ### STEP 9 | Stored procedure that rebuilds a summary table (CTAS in a procedure)
-- > A common pattern: a reporting table rebuilt after every load, so BI reads a pre-aggregated table. Run the DROP first, then STEP 9b.
DROP PROCEDURE IF EXISTS dbo.usp_RefreshSalesSummary;


-- ### STEP 9b | Create usp_RefreshSalesSummary (run alone)
CREATE PROCEDURE dbo.usp_RefreshSalesSummary
AS
BEGIN
    DROP TABLE IF EXISTS dbo.SalesSummaryMonthly;

    CREATE TABLE dbo.SalesSummaryMonthly AS
    SELECT d.YearNumber, d.MonthNumber, p.Category,
           SUM(f.Quantity)    AS Units,
           SUM(f.SalesAmount) AS SalesAmount
    FROM dbo.FactSales f
    JOIN dbo.DimDate    d ON d.DateKey    = f.DateKey
    JOIN dbo.DimProduct p ON p.ProductKey = f.ProductKey
    GROUP BY d.YearNumber, d.MonthNumber, p.Category;

    INSERT INTO dbo.etl_log (log_time, proc_name, rows_loaded, message)
    SELECT GETDATE(), 'usp_RefreshSalesSummary', COUNT(*), 'Summary rebuilt'
    FROM dbo.SalesSummaryMonthly;
END;


-- ### STEP 10 | Run the refresh and read the result
EXEC dbo.usp_RefreshSalesSummary;
SELECT * FROM dbo.SalesSummaryMonthly ORDER BY YearNumber, MonthNumber, Category;
SELECT * FROM dbo.etl_log ORDER BY log_time;


-- ### STEP 11 | Optimise: refresh statistics after the loads
-- > After large loads the optimiser needs fresh statistics. Label the query so you can find it in Query Insights.
UPDATE STATISTICS dbo.FactSales;
UPDATE STATISTICS dbo.DimCustomer;
UPDATE STATISTICS dbo.DimProduct;
UPDATE STATISTICS dbo.DimDate;

SELECT p.Category, SUM(f.SalesAmount) AS sales
FROM dbo.FactSales f
JOIN dbo.DimProduct p ON p.ProductKey = f.ProductKey
GROUP BY p.Category
OPTION (LABEL = 'day5_lab3_category_sales');

SELECT TOP 10 start_time, total_elapsed_time_ms, row_count, label
FROM queryinsights.exec_requests_history
WHERE label = 'day5_lab3_category_sales'
ORDER BY start_time DESC;
-- (Query Insights can take a few minutes to show new queries.)
