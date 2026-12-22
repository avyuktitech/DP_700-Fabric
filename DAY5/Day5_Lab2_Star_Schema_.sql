/* =====================================================================
   DAY 5 - LAB 2: IMPLEMENT FACT AND DIMENSION TABLES
   FactSales, DimCustomer, DimProduct, DimDate
   Target: Warehouse DW_Sales  (complete Lab 1 first)
   Run one STEP at a time.
   ===================================================================== */


-- ### STEP 1 | Create the staging tables
-- > Staging holds source data exactly as received. The star schema is built from it.
DROP TABLE IF EXISTS stg.sales_raw;
DROP TABLE IF EXISTS stg.customer_raw;
DROP TABLE IF EXISTS stg.product_raw;

CREATE TABLE stg.customer_raw (
    CustomerID   VARCHAR(10)  NOT NULL,
    CustomerName VARCHAR(100) NOT NULL,
    City         VARCHAR(50)  NULL,
    Region       VARCHAR(20)  NULL,
    Segment      VARCHAR(20)  NULL
);

CREATE TABLE stg.product_raw (
    ProductID    VARCHAR(10)  NOT NULL,
    ProductName  VARCHAR(100) NOT NULL,
    Category     VARCHAR(30)  NULL,
    SubCategory  VARCHAR(30)  NULL,
    UnitPrice    DECIMAL(10,2) NULL
);

CREATE TABLE stg.sales_raw (
    OrderID      VARCHAR(12)  NOT NULL,
    OrderLine    INT          NOT NULL,
    OrderDate    DATE         NOT NULL,
    CustomerID   VARCHAR(10)  NOT NULL,
    ProductID    VARCHAR(10)  NOT NULL,
    Quantity     INT          NOT NULL,
    UnitPrice    DECIMAL(10,2) NOT NULL,
    Discount     DECIMAL(10,2) NOT NULL
);


-- ### STEP 2 | Load sample data into staging
-- > 6 customers, 5 products and 10 order lines. Total sales amount after discounts = 100,850.
INSERT INTO stg.customer_raw VALUES
 ('CU001','Asha Traders','Mumbai','West','Retail'),
 ('CU002','Bharat Foods','Chennai','South','Retail'),
 ('CU003','Cityline Mart','Delhi','North','Wholesale'),
 ('CU004','Deccan Supplies','Hyderabad','South','Wholesale'),
 ('CU005','Eastern Bazaar','Kolkata','East','Retail'),
 ('CU006','Fresh Basket','Pune','West','Retail');

INSERT INTO stg.product_raw VALUES
 ('P001','Notebook A5','Stationery','Paper',60.00),
 ('P002','Gel Pen Pack','Stationery','Writing',120.00),
 ('P003','Desk Lamp','Electronics','Lighting',850.00),
 ('P004','USB Hub','Electronics','Accessories',700.00),
 ('P005','Office Chair','Furniture','Seating',4500.00);

INSERT INTO stg.sales_raw VALUES
 ('SO1001',1,'2025-01-05','CU001','P001',100,60.00,0),
 ('SO1001',2,'2025-01-05','CU001','P002',50,120.00,300),
 ('SO1002',1,'2025-01-18','CU002','P003',10,850.00,0),
 ('SO1003',1,'2025-02-02','CU003','P005',4,4500.00,900),
 ('SO1003',2,'2025-02-02','CU003','P004',6,700.00,0),
 ('SO1004',1,'2025-02-20','CU004','P001',500,60.00,1500),
 ('SO1005',1,'2025-03-11','CU005','P002',80,120.00,0),
 ('SO1006',1,'2025-03-25','CU001','P003',5,850.00,0),
 ('SO1007',1,'2025-04-07','CU006','P004',12,700.00,400),
 ('SO1008',1,'2025-04-15','CU002','P005',2,4500.00,0);

SELECT 'customer_raw' AS tbl, COUNT(*) AS row_count FROM stg.customer_raw
UNION ALL SELECT 'product_raw', COUNT(*) FROM stg.product_raw
UNION ALL SELECT 'sales_raw',   COUNT(*) FROM stg.sales_raw;


-- ### STEP 3 | Create the dimension tables
-- > Each dimension has a surrogate key (our own integer key) plus the business key from the source.
-- > Primary and foreign keys in Fabric are NOT ENFORCED: they document the model and help the optimiser, but the engine does not check them.
-- > Fabric does not allow PRIMARY KEY inside CREATE TABLE. Create the table first, then add the key with ALTER TABLE ... NOT ENFORCED (last three statements of this step).
DROP TABLE IF EXISTS dbo.FactSales;
DROP TABLE IF EXISTS dbo.DimCustomer;
DROP TABLE IF EXISTS dbo.DimProduct;
DROP TABLE IF EXISTS dbo.DimDate;

CREATE TABLE dbo.DimCustomer (
    CustomerKey  INT          NOT NULL,
    CustomerID   VARCHAR(10)  NOT NULL,
    CustomerName VARCHAR(100) NOT NULL,
    City         VARCHAR(50)  NULL,
    Region       VARCHAR(20)  NULL,
    Segment      VARCHAR(20)  NULL
);

CREATE TABLE dbo.DimProduct (
    ProductKey   INT          NOT NULL,
    ProductID    VARCHAR(10)  NOT NULL,
    ProductName  VARCHAR(100) NOT NULL,
    Category     VARCHAR(30)  NULL,
    SubCategory  VARCHAR(30)  NULL,
    ListPrice    DECIMAL(10,2) NULL
);

CREATE TABLE dbo.DimDate (
    DateKey       INT         NOT NULL,   -- yyyymmdd
    FullDate      DATE        NOT NULL,
    DayOfMonth    INT         NOT NULL,
    DayName       VARCHAR(10) NOT NULL,
    MonthNumber   INT         NOT NULL,
    MonthName     VARCHAR(10) NOT NULL,
    QuarterNumber INT         NOT NULL,
    YearNumber    INT         NOT NULL,
    IsWeekend     BIT         NOT NULL
);

ALTER TABLE dbo.DimCustomer ADD CONSTRAINT PK_DimCustomer PRIMARY KEY NONCLUSTERED (CustomerKey) NOT ENFORCED;
ALTER TABLE dbo.DimProduct ADD CONSTRAINT PK_DimProduct PRIMARY KEY NONCLUSTERED (ProductKey) NOT ENFORCED;
ALTER TABLE dbo.DimDate ADD CONSTRAINT PK_DimDate PRIMARY KEY NONCLUSTERED (DateKey) NOT ENFORCED;


-- ### STEP 4 | Create the fact table
-- > Grain of FactSales: ONE ROW PER ORDER LINE. Measures: Quantity, UnitPrice, DiscountAmount, SalesAmount.
CREATE TABLE dbo.FactSales (
    SalesOrderID   VARCHAR(12)   NOT NULL,
    OrderLine      INT           NOT NULL,
    DateKey        INT           NOT NULL,
    CustomerKey    INT           NOT NULL,
    ProductKey     INT           NOT NULL,
    Quantity       INT           NOT NULL,
    UnitPrice      DECIMAL(10,2) NOT NULL,
    DiscountAmount DECIMAL(10,2) NOT NULL,
    SalesAmount    DECIMAL(12,2) NOT NULL
);


-- ### STEP 5 | Load DimCustomer and DimProduct
-- > No IDENTITY column: we generate surrogate keys with ROW_NUMBER().
INSERT INTO dbo.DimCustomer (CustomerKey, CustomerID, CustomerName, City, Region, Segment)
SELECT ROW_NUMBER() OVER (ORDER BY CustomerID), CustomerID, CustomerName, City, Region, Segment
FROM stg.customer_raw;

INSERT INTO dbo.DimProduct (ProductKey, ProductID, ProductName, Category, SubCategory, ListPrice)
SELECT ROW_NUMBER() OVER (ORDER BY ProductID), ProductID, ProductName, Category, SubCategory, UnitPrice
FROM stg.product_raw;

SELECT * FROM dbo.DimCustomer ORDER BY CustomerKey;
SELECT * FROM dbo.DimProduct  ORDER BY ProductKey;


-- ### STEP 6 | Generate DimDate for 2025 (no recursive CTE needed)
-- > A numbers table built from three cross-joined digit lists gives 1,000 rows; we take 365 days.
INSERT INTO dbo.DimDate
SELECT CAST(YEAR(d.dt) * 10000 + MONTH(d.dt) * 100 + DAY(d.dt) AS INT) AS DateKey,
       d.dt                              AS FullDate,
       DAY(d.dt)                         AS DayOfMonth,
       DATENAME(WEEKDAY, d.dt)           AS DayName,
       MONTH(d.dt)                       AS MonthNumber,
       DATENAME(MONTH, d.dt)             AS MonthName,
       DATEPART(QUARTER, d.dt)           AS QuarterNumber,
       YEAR(d.dt)                        AS YearNumber,
       CASE WHEN DATENAME(WEEKDAY, d.dt) IN ('Saturday','Sunday') THEN 1 ELSE 0 END AS IsWeekend
FROM (
    SELECT TOP (365)
           DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY a.x, b.x, c.x) - 1, CAST('2025-01-01' AS DATE)) AS dt
    FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) a(x)
    CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) b(x)
    CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) c(x)
) d;

SELECT COUNT(*) AS date_rows, MIN(FullDate) AS first_day, MAX(FullDate) AS last_day FROM dbo.DimDate;


-- ### STEP 7 | Load FactSales (surrogate-key lookup)
-- > The fact stores keys, not names: each business key (CustomerID, ProductID, OrderDate) is looked up in its dimension.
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
JOIN dbo.DimProduct  p ON p.ProductID  = s.ProductID;

SELECT COUNT(*) AS fact_rows, SUM(SalesAmount) AS total_sales FROM dbo.FactSales;
-- Expected: fact_rows = 10, total_sales = 100850.00


-- ### STEP 8 | Add NOT ENFORCED foreign keys
-- > Documents the relationships so BI tools and the optimiser understand the star.
ALTER TABLE dbo.FactSales ADD CONSTRAINT FK_FactSales_DimDate
    FOREIGN KEY (DateKey) REFERENCES dbo.DimDate (DateKey) NOT ENFORCED;
ALTER TABLE dbo.FactSales ADD CONSTRAINT FK_FactSales_DimCustomer
    FOREIGN KEY (CustomerKey) REFERENCES dbo.DimCustomer (CustomerKey) NOT ENFORCED;
ALTER TABLE dbo.FactSales ADD CONSTRAINT FK_FactSales_DimProduct
    FOREIGN KEY (ProductKey) REFERENCES dbo.DimProduct (ProductKey) NOT ENFORCED;


-- ### STEP 9 | Validate: orphan check and star query
-- > Because keys are not enforced, YOU must check integrity. Expected orphan count = 0.
SELECT COUNT(*) AS orphan_rows
FROM dbo.FactSales f
LEFT JOIN dbo.DimCustomer c ON c.CustomerKey = f.CustomerKey
LEFT JOIN dbo.DimProduct  p ON p.ProductKey  = f.ProductKey
LEFT JOIN dbo.DimDate     d ON d.DateKey     = f.DateKey
WHERE c.CustomerKey IS NULL OR p.ProductKey IS NULL OR d.DateKey IS NULL;

-- Sales by month and category (the classic star query: fact joined to dimensions)
SELECT d.MonthNumber, d.MonthName, p.Category, SUM(f.SalesAmount) AS sales
FROM dbo.FactSales f
JOIN dbo.DimDate    d ON d.DateKey    = f.DateKey
JOIN dbo.DimProduct p ON p.ProductKey = f.ProductKey
GROUP BY d.MonthNumber, d.MonthName, p.Category
ORDER BY d.MonthNumber, p.Category;
-- Expected monthly totals: Jan 20200, Feb 49800, Mar 13850, Apr 17000

-- Sales by region and segment
SELECT c.Region, c.Segment, SUM(f.SalesAmount) AS sales
FROM dbo.FactSales f
JOIN dbo.DimCustomer c ON c.CustomerKey = f.CustomerKey
GROUP BY c.Region, c.Segment
ORDER BY c.Region, c.Segment;
