/* =====================================================================
   DAY 7 - DP-700 - MINI PROJECTS (COVID-19 vaccination + population)
   Warehouse WH_Health. Reads gold tables from lakehouse LH_Health
   (same workspace) through its SQL analytics endpoint.

   Run the whole file once in WH_Health > New SQL query.
   Procedures/views use EXEC(N'...') so the file runs in one go
   (avoids Msg 111). Inside them single quotes are doubled ('').
   ===================================================================== */

-- ### STEP 1 | Tables
DROP TABLE IF EXISTS dbo.CoverageDaily;
CREATE TABLE dbo.CoverageDaily
(
    StateCode          varchar(2)     NOT NULL,
    StateName          varchar(50)    NOT NULL,
    CovDate            date           NOT NULL,
    Dose1              bigint         NOT NULL,
    Dose2              bigint         NOT NULL,
    Booster            bigint         NOT NULL,
    CumDose1           bigint         NOT NULL,
    CumDose2           bigint         NOT NULL,
    CumBooster         bigint         NOT NULL,
    AdultPopulation    bigint         NOT NULL,
    Dose1CoveragePct   decimal(9,3)   NOT NULL,
    Dose2CoveragePct   decimal(9,3)   NOT NULL,
    PopulationVersion  int            NOT NULL,
    PipelineRunID      varchar(100)   NULL,
    LoadedAt           datetime2(6)   NOT NULL
);

DROP TABLE IF EXISTS dbo.EtlRunLog;
CREATE TABLE dbo.EtlRunLog
(
    LogTime        datetime2(6)   NOT NULL,
    PipelineName   varchar(200)   NOT NULL,
    PipelineRunID  varchar(100)   NULL,
    Status         varchar(20)    NOT NULL,     -- Succeeded | Failed | Warning
    RowsLoaded     int            NULL,
    Message        varchar(4000)  NULL
);

-- Control table for "re-run from the failed step" (Mini project 3)
DROP TABLE IF EXISTS dbo.JobStatus;
CREATE TABLE dbo.JobStatus
(
    BatchID        varchar(50)    NOT NULL,     -- e.g. POP-2025-v2
    JobName        varchar(100)   NOT NULL,     -- IngestPopulation | RecomputeGold | LoadWarehouse
    Status         varchar(20)    NOT NULL,     -- Running | Succeeded | Failed
    Attempts       int            NOT NULL,
    UpdatedAt      datetime2(6)   NOT NULL,
    Message        varchar(4000)  NULL
);


-- ### STEP 2 | Load procedure: full reload of the gold table (idempotent)
DROP PROCEDURE IF EXISTS dbo.usp_Load_Coverage;
EXEC(N'
CREATE PROCEDURE dbo.usp_Load_Coverage
    @PipelineRunID varchar(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @rows int;
    BEGIN TRY
        BEGIN TRANSACTION;
        DELETE FROM dbo.CoverageDaily;

        INSERT INTO dbo.CoverageDaily
        SELECT state_code, state_name, CAST([date] AS date), dose1, dose2, booster,
               cum_dose1, cum_dose2, cum_booster, adult_population,
               CAST(dose1_coverage_pct AS decimal(9,3)), CAST(dose2_coverage_pct AS decimal(9,3)),
               population_version, @PipelineRunID, SYSDATETIME()
        FROM LH_Health.dbo.gold_coverage_daily;

        SET @rows = (SELECT COUNT(*) FROM dbo.CoverageDaily);
        IF @rows = 0
            THROW 50001, ''gold_coverage_daily is empty - run MP03 first, or wait for the SQL endpoint sync and retry.'', 1;

        INSERT INTO dbo.EtlRunLog VALUES (SYSDATETIME(), ''usp_Load_Coverage'', @PipelineRunID, ''Succeeded'', @rows, ''CoverageDaily reloaded'');
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
');


-- ### STEP 3 | Logging procedure (failure / warning paths)
DROP PROCEDURE IF EXISTS dbo.usp_Log_Run;
EXEC(N'
CREATE PROCEDURE dbo.usp_Log_Run
    @PipelineName  varchar(200),
    @PipelineRunID varchar(100),
    @Status        varchar(20),
    @Message       varchar(4000)
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.EtlRunLog VALUES (SYSDATETIME(), @PipelineName, @PipelineRunID, @Status, NULL, LEFT(@Message, 4000));
END;
');


-- ### STEP 4 | Job status procedure (Mini project 3)
DROP PROCEDURE IF EXISTS dbo.usp_Job_SetStatus;
EXEC(N'
CREATE PROCEDURE dbo.usp_Job_SetStatus
    @BatchID varchar(50),
    @JobName varchar(100),
    @Status  varchar(20),
    @Message varchar(4000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @attempts int = ISNULL((SELECT MAX(Attempts) FROM dbo.JobStatus
                                    WHERE BatchID = @BatchID AND JobName = @JobName), 0);
    IF @Status = ''Running'' SET @attempts = @attempts + 1;

    DELETE FROM dbo.JobStatus WHERE BatchID = @BatchID AND JobName = @JobName;
    INSERT INTO dbo.JobStatus (BatchID, JobName, Status, Attempts, UpdatedAt, Message)
    VALUES (@BatchID, @JobName, @Status, @attempts, SYSDATETIME(), LEFT(@Message, 4000));
END;
');


-- ### STEP 5 | Reporting view
DROP VIEW IF EXISTS dbo.vw_CoverageLatest;
EXEC(N'
CREATE VIEW dbo.vw_CoverageLatest
AS
SELECT c.StateCode, c.StateName, c.CovDate, c.CumDose1, c.CumDose2, c.CumBooster,
       c.AdultPopulation, c.Dose1CoveragePct, c.Dose2CoveragePct, c.PopulationVersion
FROM dbo.CoverageDaily AS c
WHERE c.CovDate = (SELECT MAX(x.CovDate) FROM dbo.CoverageDaily AS x WHERE x.StateCode = c.StateCode);
');


-- ### STEP 6 | Queries used in the mini projects (run when needed)
-- Lookup used by Mini project 3 (has this job already succeeded for the batch?)
-- SELECT COUNT(*) AS done FROM dbo.JobStatus WHERE BatchID = 'POP-2025-v2' AND JobName = 'RecomputeGold' AND Status = 'Succeeded';
-- SELECT * FROM dbo.vw_CoverageLatest ORDER BY StateCode;
-- SELECT * FROM dbo.EtlRunLog ORDER BY LogTime DESC;
-- SELECT * FROM dbo.JobStatus ORDER BY BatchID, JobName;
