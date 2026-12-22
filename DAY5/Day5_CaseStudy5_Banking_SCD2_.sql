/* =====================================================================
   DAY 5 - CASE STUDY 5: BANKING STAR SCHEMA WITH SCD TYPE 2
   Scenario: a retail bank must report balances by customer segment
   as of ANY past date. Customers change segment and branch.
   Target: Warehouse DW_Sales   |   Schemas: stg (staging), bank (model)
   The whole file can run in one go: the two procedures are created
   with EXEC(N'...') so CREATE PROCEDURE is the first statement of its
   own batch (fixes Msg 111). You can still run one STEP at a time.
   ===================================================================== */


-- ### STEP 1 | Create schemas
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'stg')  EXEC('CREATE SCHEMA stg');
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'bank') EXEC('CREATE SCHEMA bank');


-- ### STEP 2 | Create the dimensional model (design answer)
-- > GRAIN of the fact: one row per ACCOUNT per MONTH-END SNAPSHOT DATE (a periodic snapshot fact). Measure: BalanceAmount (semi-additive: sum across accounts, never across dates).
-- > DimCustomer is SCD Type 2: every change of Segment or Branch creates a new row with EffectiveFrom / EffectiveTo / IsCurrent.
-- > The fact stores the CustomerKey of the version that was valid on the snapshot date. That is what makes "as of" reports correct.
-- > Primary keys are added with ALTER TABLE ... NOT ENFORCED after the tables are created (Fabric does not allow PRIMARY KEY inside CREATE TABLE).
DROP TABLE IF EXISTS bank.FactAccountBalance;
DROP TABLE IF EXISTS bank.DimCustomer;
DROP TABLE IF EXISTS bank.DimAccount;
DROP TABLE IF EXISTS bank.DimDate;

CREATE TABLE bank.DimCustomer (
    CustomerKey   INT           NOT NULL,   -- surrogate key (one per VERSION)
    CustomerID    VARCHAR(10)   NOT NULL,   -- business key (same for all versions)
    CustomerName  VARCHAR(100)  NOT NULL,
    Segment       VARCHAR(20)   NOT NULL,   -- tracked attribute
    BranchCode    VARCHAR(10)   NOT NULL,   -- tracked attribute
    BranchName    VARCHAR(50)   NULL,
    EffectiveFrom DATE          NOT NULL,
    EffectiveTo   DATE          NOT NULL,   -- 9999-12-31 for the current version
    IsCurrent     BIT           NOT NULL
);

CREATE TABLE bank.DimAccount (
    AccountKey  INT         NOT NULL,
    AccountID   VARCHAR(10) NOT NULL,
    AccountType VARCHAR(20) NULL
);

CREATE TABLE bank.DimDate (
    DateKey       INT         NOT NULL,
    FullDate      DATE        NOT NULL,
    MonthNumber   INT         NOT NULL,
    MonthName     VARCHAR(10) NOT NULL,
    QuarterNumber INT         NOT NULL,
    YearNumber    INT         NOT NULL,
    IsMonthEnd    BIT         NOT NULL
);

CREATE TABLE bank.FactAccountBalance (
    DateKey       INT           NOT NULL,
    AccountKey    INT           NOT NULL,
    CustomerKey   INT           NOT NULL,   -- customer VERSION valid on that date
    BalanceAmount DECIMAL(14,2) NOT NULL
);

ALTER TABLE bank.DimCustomer ADD CONSTRAINT PK_bank_DimCustomer PRIMARY KEY NONCLUSTERED (CustomerKey) NOT ENFORCED;
ALTER TABLE bank.DimAccount ADD CONSTRAINT PK_bank_DimAccount PRIMARY KEY NONCLUSTERED (AccountKey) NOT ENFORCED;
ALTER TABLE bank.DimDate ADD CONSTRAINT PK_bank_DimDate PRIMARY KEY NONCLUSTERED (DateKey) NOT ENFORCED;


-- ### STEP 3 | Generate bank.DimDate for 2025
INSERT INTO bank.DimDate
SELECT CAST(YEAR(d.dt) * 10000 + MONTH(d.dt) * 100 + DAY(d.dt) AS INT),
       d.dt,
       MONTH(d.dt),
       DATENAME(MONTH, d.dt),
       DATEPART(QUARTER, d.dt),
       YEAR(d.dt),
       CASE WHEN d.dt = EOMONTH(d.dt) THEN 1 ELSE 0 END
FROM (
    SELECT TOP (365)
           DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY a.x, b.x, c.x) - 1, CAST('2025-01-01' AS DATE)) AS dt
    FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) a(x)
    CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) b(x)
    CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) c(x)
) d;

SELECT COUNT(*) AS date_rows FROM bank.DimDate;


-- ### STEP 4 | Create the staging tables
-- > stg.customer_snapshot always holds the LATEST extract from the core banking system (replaced on each run).
-- > stg.balance_snapshot holds month-end balances with the customer that owns the account.
DROP TABLE IF EXISTS stg.customer_snapshot;
DROP TABLE IF EXISTS stg.balance_snapshot;

CREATE TABLE stg.customer_snapshot (
    CustomerID   VARCHAR(10)  NOT NULL,
    CustomerName VARCHAR(100) NOT NULL,
    Segment      VARCHAR(20)  NOT NULL,
    BranchCode   VARCHAR(10)  NOT NULL,
    BranchName   VARCHAR(50)  NULL
);

CREATE TABLE stg.balance_snapshot (
    SnapshotDate  DATE          NOT NULL,
    AccountID     VARCHAR(10)   NOT NULL,
    AccountType   VARCHAR(20)   NULL,
    CustomerID    VARCHAR(10)   NOT NULL,
    BalanceAmount DECIMAL(14,2) NOT NULL
);

DROP TABLE IF EXISTS bank.etl_log;
CREATE TABLE bank.etl_log (
    log_time    DATETIME2(6) NOT NULL,
    proc_name   VARCHAR(100) NOT NULL,
    load_date   DATE         NULL,
    rows_closed INT          NULL,
    rows_added  INT          NULL
);


-- ### STEP 5 | Create the SCD Type 2 load procedure
-- > Logic: (1) expire the current row of every customer whose Segment or Branch changed; (2) insert a new current row for every customer that has no current row (brand-new customers and the ones just expired).
-- > Created through EXEC(N'...') so it can run together with the other steps.
DROP PROCEDURE IF EXISTS bank.usp_Load_DimCustomer_SCD2;


-- ### STEP 5b | Create bank.usp_Load_DimCustomer_SCD2
EXEC(N'
CREATE PROCEDURE bank.usp_Load_DimCustomer_SCD2
    @LoadDate DATE
AS
BEGIN
    DECLARE @MaxKey INT, @closed INT, @before INT, @after INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        SET @before = (SELECT COUNT(*) FROM bank.DimCustomer);
        SET @closed = (SELECT COUNT(*)
                       FROM bank.DimCustomer d
                       JOIN stg.customer_snapshot s ON s.CustomerID = d.CustomerID
                       WHERE d.IsCurrent = 1
                         AND (d.Segment <> s.Segment OR d.BranchCode <> s.BranchCode));

        -- 1) Close the old version of changed customers
        UPDATE d
        SET EffectiveTo = DATEADD(DAY, -1, @LoadDate),
            IsCurrent   = 0
        FROM bank.DimCustomer d
        JOIN stg.customer_snapshot s ON s.CustomerID = d.CustomerID
        WHERE d.IsCurrent = 1
          AND (d.Segment <> s.Segment OR d.BranchCode <> s.BranchCode);

        -- 2) Insert new versions (new customers + customers just closed)
        SET @MaxKey = (SELECT ISNULL(MAX(CustomerKey), 0) FROM bank.DimCustomer);

        INSERT INTO bank.DimCustomer
              (CustomerKey, CustomerID, CustomerName, Segment, BranchCode, BranchName, EffectiveFrom, EffectiveTo, IsCurrent)
        SELECT @MaxKey + ROW_NUMBER() OVER (ORDER BY s.CustomerID),
               s.CustomerID, s.CustomerName, s.Segment, s.BranchCode, s.BranchName,
               @LoadDate, CAST(''9999-12-31'' AS DATE), 1
        FROM stg.customer_snapshot s
        WHERE NOT EXISTS (SELECT 1 FROM bank.DimCustomer d
                          WHERE d.CustomerID = s.CustomerID AND d.IsCurrent = 1);

        SET @after = (SELECT COUNT(*) FROM bank.DimCustomer);

        INSERT INTO bank.etl_log (log_time, proc_name, load_date, rows_closed, rows_added)
        VALUES (GETDATE(), ''usp_Load_DimCustomer_SCD2'', @LoadDate, @closed, @after - @before);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
');


-- ### STEP 6 | LOAD 1 - initial load, 2025-01-01
-- > Five customers arrive. Expect 5 rows added, 0 closed.
DELETE FROM stg.customer_snapshot;
INSERT INTO stg.customer_snapshot VALUES
 ('C001','Anil Kumar',   'Mass',     'BR01','Mumbai Central'),
 ('C002','Bela Shah',    'Mass',     'BR01','Mumbai Central'),
 ('C003','Chitra Rao',   'Affluent', 'BR02','Bengaluru MG Road'),
 ('C004','Dev Patel',    'Mass',     'BR02','Bengaluru MG Road'),
 ('C005','Esha Nair',    'Mass',     'BR03','Kochi Marine Drive');

EXEC bank.usp_Load_DimCustomer_SCD2 @LoadDate = '2025-01-01';
SELECT * FROM bank.etl_log ORDER BY log_time;


-- ### STEP 7 | LOAD 2 - 2025-04-01
-- > Changes: C001 Mass -> Affluent (segment); C002 moves BR01 -> BR04 (branch); C006 is a new customer. Expect 2 closed, 3 added.
DELETE FROM stg.customer_snapshot;
INSERT INTO stg.customer_snapshot VALUES
 ('C001','Anil Kumar',   'Affluent', 'BR01','Mumbai Central'),
 ('C002','Bela Shah',    'Mass',     'BR04','Delhi Connaught Place'),
 ('C003','Chitra Rao',   'Affluent', 'BR02','Bengaluru MG Road'),
 ('C004','Dev Patel',    'Mass',     'BR02','Bengaluru MG Road'),
 ('C005','Esha Nair',    'Mass',     'BR03','Kochi Marine Drive'),
 ('C006','Farhan Ali',   'Mass',     'BR01','Mumbai Central');

EXEC bank.usp_Load_DimCustomer_SCD2 @LoadDate = '2025-04-01';
SELECT * FROM bank.etl_log ORDER BY log_time;


-- ### STEP 8 | LOAD 3 - 2025-09-01
-- > Changes: C001 Affluent -> Private; C003 moves BR02 -> BR05; C004 Mass -> Affluent. Expect 3 closed, 3 added.
DELETE FROM stg.customer_snapshot;
INSERT INTO stg.customer_snapshot VALUES
 ('C001','Anil Kumar',   'Private',  'BR01','Mumbai Central'),
 ('C002','Bela Shah',    'Mass',     'BR04','Delhi Connaught Place'),
 ('C003','Chitra Rao',   'Affluent', 'BR05','Pune Koregaon Park'),
 ('C004','Dev Patel',    'Affluent', 'BR02','Bengaluru MG Road'),
 ('C005','Esha Nair',    'Mass',     'BR03','Kochi Marine Drive'),
 ('C006','Farhan Ali',   'Mass',     'BR01','Mumbai Central');

EXEC bank.usp_Load_DimCustomer_SCD2 @LoadDate = '2025-09-01';
SELECT * FROM bank.etl_log ORDER BY log_time;


-- ### STEP 9 | Inspect the history
-- > 11 rows in total: C001 has 3 versions, C002/C003/C004 have 2, C005 and C006 have 1. Exactly one IsCurrent = 1 row per customer.
SELECT CustomerKey, CustomerID, Segment, BranchCode, EffectiveFrom, EffectiveTo, IsCurrent
FROM bank.DimCustomer
ORDER BY CustomerID, EffectiveFrom;

SELECT CustomerID, COUNT(*) AS versions, SUM(CAST(IsCurrent AS INT)) AS current_rows
FROM bank.DimCustomer
GROUP BY CustomerID
ORDER BY CustomerID;


-- ### STEP 10 | Stage the month-end balances
-- > Three month-end snapshots: 2025-02-28, 2025-06-30 and 2025-10-31.
DELETE FROM stg.balance_snapshot;
INSERT INTO stg.balance_snapshot VALUES
 ('2025-02-28','A001','Savings','C001', 12000),
 ('2025-02-28','A002','Savings','C002',  8000),
 ('2025-02-28','A003','Current','C003', 95000),
 ('2025-02-28','A004','Savings','C004', 15000),
 ('2025-02-28','A005','Savings','C005',  6000),
 ('2025-06-30','A001','Savings','C001', 14000),
 ('2025-06-30','A002','Savings','C002',  8500),
 ('2025-06-30','A003','Current','C003', 97000),
 ('2025-06-30','A004','Savings','C004', 16000),
 ('2025-06-30','A005','Savings','C005',  6500),
 ('2025-06-30','A006','Savings','C006',  3000),
 ('2025-10-31','A001','Savings','C001',250000),
 ('2025-10-31','A002','Savings','C002',  9000),
 ('2025-10-31','A003','Current','C003', 99000),
 ('2025-10-31','A004','Savings','C004', 40000),
 ('2025-10-31','A005','Savings','C005',  7000),
 ('2025-10-31','A006','Savings','C006',  3500);

-- DimAccount from the distinct accounts
INSERT INTO bank.DimAccount (AccountKey, AccountID, AccountType)
SELECT ROW_NUMBER() OVER (ORDER BY AccountID), AccountID, MAX(AccountType)
FROM stg.balance_snapshot
GROUP BY AccountID;


-- ### STEP 11 | Create the fact load procedure
-- > The key step: for each snapshot date, find the customer VERSION whose date range contains that date. Created through EXEC(N'...') so it can run together with the other steps.
DROP PROCEDURE IF EXISTS bank.usp_Load_FactAccountBalance;


-- ### STEP 11b | Create bank.usp_Load_FactAccountBalance
EXEC(N'
CREATE PROCEDURE bank.usp_Load_FactAccountBalance
    @SnapshotDate DATE
AS
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;

        -- idempotent: remove the date first so re-runs do not duplicate
        DELETE FROM bank.FactAccountBalance
        WHERE DateKey = YEAR(@SnapshotDate) * 10000 + MONTH(@SnapshotDate) * 100 + DAY(@SnapshotDate);

        INSERT INTO bank.FactAccountBalance (DateKey, AccountKey, CustomerKey, BalanceAmount)
        SELECT dd.DateKey, a.AccountKey, c.CustomerKey, b.BalanceAmount
        FROM stg.balance_snapshot b
        JOIN bank.DimDate     dd ON dd.FullDate  = b.SnapshotDate
        JOIN bank.DimAccount  a  ON a.AccountID  = b.AccountID
        JOIN bank.DimCustomer c  ON c.CustomerID = b.CustomerID
                                AND b.SnapshotDate BETWEEN c.EffectiveFrom AND c.EffectiveTo
        WHERE b.SnapshotDate = @SnapshotDate;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
');


-- ### STEP 12 | Load the three snapshots
EXEC bank.usp_Load_FactAccountBalance @SnapshotDate = '2025-02-28';
EXEC bank.usp_Load_FactAccountBalance @SnapshotDate = '2025-06-30';
EXEC bank.usp_Load_FactAccountBalance @SnapshotDate = '2025-10-31';

SELECT COUNT(*) AS fact_rows FROM bank.FactAccountBalance;   -- Expected 17


-- ### STEP 13 | THE "AS OF DATE" QUERY - balances by segment on any past date
-- > Change @AsOfDate to any loaded month-end. Because the fact points to the customer VERSION valid on that date, the segment is the segment AT THAT TIME.
-- > Expected for 2025-02-28: Mass 41000 (4 customers), Affluent 95000 (1).
-- > Expected for 2025-06-30: Mass 34000 (4), Affluent 111000 (2).
-- > Expected for 2025-10-31: Mass 19500 (3), Affluent 139000 (2), Private 250000 (1).
DECLARE @AsOfDate DATE = '2025-06-30';

SELECT c.Segment,
       COUNT(DISTINCT c.CustomerID) AS Customers,
       SUM(f.BalanceAmount)         AS TotalBalance
FROM bank.FactAccountBalance f
JOIN bank.DimDate     d ON d.DateKey     = f.DateKey
JOIN bank.DimCustomer c ON c.CustomerKey = f.CustomerKey
WHERE d.FullDate = @AsOfDate
GROUP BY c.Segment
ORDER BY c.Segment;


-- ### STEP 14 | Point-in-time dimension query (segment of each customer on a date)
-- > The general SCD2 pattern: a date falls inside exactly one version's [EffectiveFrom, EffectiveTo] range.
DECLARE @AsOf DATE = '2025-05-15';

SELECT CustomerID, CustomerName, Segment, BranchCode
FROM bank.DimCustomer
WHERE @AsOf BETWEEN EffectiveFrom AND EffectiveTo
ORDER BY CustomerID;


-- ### STEP 15 | Why SCD2 matters: compare with "current segment" reporting
-- > If we always used each customer's CURRENT segment, June balances would be misreported: C001 (Affluent in June) would show as Private.
SELECT cur.Segment AS CurrentSegmentView, SUM(f.BalanceAmount) AS TotalBalance_June
FROM bank.FactAccountBalance f
JOIN bank.DimDate d        ON d.DateKey = f.DateKey
JOIN bank.DimCustomer v    ON v.CustomerKey = f.CustomerKey
JOIN bank.DimCustomer cur  ON cur.CustomerID = v.CustomerID AND cur.IsCurrent = 1
WHERE d.FullDate = '2025-06-30'
GROUP BY cur.Segment
ORDER BY cur.Segment;
-- Expected (WRONG for June): Affluent 113000, Mass 18000, Private 14000.
-- Correct June answer from STEP 13: Affluent 111000, Mass 34000, no Private. Today's segments rewrite history.


-- ### STEP 16 | Data quality checks for the dimension
-- > Rules: exactly one current row per customer, no overlapping ranges, no gaps. Each query should return 0 rows.
-- Customers with not exactly one current row
SELECT CustomerID, SUM(CAST(IsCurrent AS INT)) AS current_rows
FROM bank.DimCustomer
GROUP BY CustomerID
HAVING SUM(CAST(IsCurrent AS INT)) <> 1;

-- Overlapping versions for the same customer
SELECT a.CustomerID, a.CustomerKey AS key_a, b.CustomerKey AS key_b
FROM bank.DimCustomer a
JOIN bank.DimCustomer b
  ON a.CustomerID = b.CustomerID AND a.CustomerKey < b.CustomerKey
 AND a.EffectiveFrom <= b.EffectiveTo AND b.EffectiveFrom <= a.EffectiveTo;


-- ### STEP 17 | Clean up (optional) - commented out so a full run keeps the results; select and run to clean up
-- DROP PROCEDURE IF EXISTS bank.usp_Load_FactAccountBalance;
-- DROP PROCEDURE IF EXISTS bank.usp_Load_DimCustomer_SCD2;
-- DROP TABLE IF EXISTS bank.FactAccountBalance;
-- DROP TABLE IF EXISTS bank.DimCustomer;
-- DROP TABLE IF EXISTS bank.DimAccount;
-- DROP TABLE IF EXISTS bank.DimDate;
-- DROP TABLE IF EXISTS bank.etl_log;
-- DROP TABLE IF EXISTS stg.customer_snapshot;
-- DROP TABLE IF EXISTS stg.balance_snapshot;
