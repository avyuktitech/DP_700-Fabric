/* =====================================================================
   DAY 7 - DP-700 - DATA PIPELINE ORCHESTRATION
   Warehouse WH_Insurance : gold table, run log, load + log procedures
   Reads silver tables from lakehouse LH_Insurance (same workspace)
   through its SQL analytics endpoint: LH_Insurance.dbo.<table>.

   Run the whole file once in WH_Insurance > New SQL query.
   Procedures are created with EXEC(N'...') so the file runs in one go
   (avoids Msg 111). Inside them single quotes are doubled ('').
   ===================================================================== */

-- ### STEP 1 | Gold fact table and run log
DROP TABLE IF EXISTS dbo.FactClaim;
CREATE TABLE dbo.FactClaim
(
    RunDate       date           NOT NULL,
    ClaimID       varchar(20)    NOT NULL,
    PolicyID      varchar(10)    NOT NULL,
    Product       varchar(20)    NOT NULL,
    Region        varchar(20)    NOT NULL,
    ClaimDate     date           NOT NULL,
    ClaimStatus   varchar(20)    NOT NULL,
    ClaimAmount   decimal(14,2)  NOT NULL,
    PaidAmount    decimal(14,2)  NOT NULL,
    PipelineRunID varchar(100)   NULL,
    LoadedAt      datetime2(6)   NOT NULL
);

DROP TABLE IF EXISTS dbo.EtlRunLog;
CREATE TABLE dbo.EtlRunLog
(
    LogTime       datetime2(6)   NOT NULL,
    PipelineName  varchar(200)   NOT NULL,
    PipelineRunID varchar(100)   NULL,
    RunDate       date           NULL,
    Status        varchar(20)    NOT NULL,   -- Succeeded | Failed
    RowsLoaded    int            NULL,
    Message       varchar(4000)  NULL
);


-- ### STEP 2 | Load procedure (called by the Stored procedure activity)
-- > Idempotent: deletes the RunDate first, so a re-run never duplicates.
DROP PROCEDURE IF EXISTS dbo.usp_Load_FactClaim;
EXEC(N'
CREATE PROCEDURE dbo.usp_Load_FactClaim
    @RunDate       date,
    @PipelineRunID varchar(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @rows int;

    BEGIN TRY
        BEGIN TRANSACTION;

        DELETE FROM dbo.FactClaim WHERE RunDate = @RunDate;

        INSERT INTO dbo.FactClaim
            (RunDate, ClaimID, PolicyID, Product, Region, ClaimDate, ClaimStatus,
             ClaimAmount, PaidAmount, PipelineRunID, LoadedAt)
        SELECT @RunDate, c.claim_id, c.policy_id, p.product, p.region,
               CAST(c.claim_date AS date), c.claim_status,
               CAST(c.claim_amount AS decimal(14,2)),
               CAST(ISNULL(y.paid, 0) AS decimal(14,2)),
               @PipelineRunID, SYSDATETIME()
        FROM LH_Insurance.dbo.silver_claims   AS c
        JOIN LH_Insurance.dbo.silver_policies AS p
             ON p.policy_id = c.policy_id AND p.load_date = c.load_date
        LEFT JOIN (SELECT claim_id, load_date, SUM(paid_amount) AS paid
                   FROM LH_Insurance.dbo.silver_payments
                   GROUP BY claim_id, load_date) AS y
             ON y.claim_id = c.claim_id AND y.load_date = c.load_date
        WHERE c.load_date = @RunDate;

        SET @rows = (SELECT COUNT(*) FROM dbo.FactClaim WHERE RunDate = @RunDate);

        IF @rows = 0
            THROW 50001, ''No silver claims found for this RunDate - check the lakehouse SQL endpoint sync.'', 1;

        INSERT INTO dbo.EtlRunLog (LogTime, PipelineName, PipelineRunID, RunDate, Status, RowsLoaded, Message)
        VALUES (SYSDATETIME(), ''PL_Master_Insurance'', @PipelineRunID, @RunDate, ''Succeeded'', @rows, ''FactClaim loaded'');

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
');


-- ### STEP 3 | Failure log procedure (called on the On fail path)
DROP PROCEDURE IF EXISTS dbo.usp_Log_Failure;
EXEC(N'
CREATE PROCEDURE dbo.usp_Log_Failure
    @PipelineName  varchar(200),
    @PipelineRunID varchar(100),
    @RunDate       date,
    @Message       varchar(4000)
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.EtlRunLog (LogTime, PipelineName, PipelineRunID, RunDate, Status, RowsLoaded, Message)
    VALUES (SYSDATETIME(), @PipelineName, @PipelineRunID, @RunDate, ''Failed'', 0, LEFT(@Message, 4000));
END;
');


-- ### STEP 4 | Manual test (after NB00, NB01 x3 and NB02 have run for 2025-12-15)
-- EXEC dbo.usp_Load_FactClaim @RunDate = '2025-12-15', @PipelineRunID = 'manual-test';
-- SELECT COUNT(*) AS fact_rows FROM dbo.FactClaim WHERE RunDate = '2025-12-15';   -- expect 40
-- SELECT * FROM dbo.EtlRunLog ORDER BY LogTime DESC;


-- ### STEP 5 | Monitoring queries for class
-- Run history
-- SELECT LogTime, PipelineName, RunDate, Status, RowsLoaded, Message FROM dbo.EtlRunLog ORDER BY LogTime DESC;
-- Claims by product and region
-- SELECT Product, Region, COUNT(*) AS Claims, SUM(ClaimAmount) AS Claimed, SUM(PaidAmount) AS Paid
-- FROM dbo.FactClaim WHERE RunDate = '2025-12-15' GROUP BY Product, Region ORDER BY Product, Region;
-- Rejected rows stay in the lakehouse
-- SELECT reject_reason, COUNT(*) FROM LH_Insurance.dbo.silver_claims_rejects GROUP BY reject_reason;
