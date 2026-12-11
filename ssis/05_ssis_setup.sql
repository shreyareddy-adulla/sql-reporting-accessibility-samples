-- Staging tables + merge proc for the PermitETL package
USE PermitDemo;
GO

DROP TABLE IF EXISTS stg.PermitImport;
GO
-- all varchar so the flat file loads as-is, conversion happens in the proc
CREATE TABLE stg.PermitImport (
    ApplicationNumber VARCHAR(50) NULL,
    ApplicantId       VARCHAR(50) NULL,
    County            VARCHAR(50) NULL,
    Status            VARCHAR(50) NULL,
    FeeAmount         VARCHAR(50) NULL,
    SubmittedOn       VARCHAR(50) NULL
);
GO

DROP TABLE IF EXISTS stg.PermitImportRejected;
GO
CREATE TABLE stg.PermitImportRejected (
    ApplicationNumber VARCHAR(50)  NULL,
    Reason            VARCHAR(200) NOT NULL,
    RejectedOn        DATETIME2    NOT NULL DEFAULT SYSDATETIME()
);
GO

CREATE OR ALTER PROCEDURE stg.usp_MergePermitImport
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Changes TABLE (MergeAction NVARCHAR(10));

    BEGIN TRY
        BEGIN TRANSACTION;

        -- TRY_CONVERT gives NULL for bad values instead of failing
        SELECT
            LTRIM(RTRIM(ApplicationNumber))       AS ApplicationNumber,
            TRY_CONVERT(INT, ApplicantId)          AS ApplicantId,
            LTRIM(RTRIM(County))                   AS County,
            UPPER(LTRIM(RTRIM(Status)))            AS Status,
            TRY_CONVERT(DECIMAL(9,2), FeeAmount)   AS FeeAmount,
            TRY_CONVERT(DATE, SubmittedOn, 23)     AS SubmittedOn   -- yyyy-mm-dd
        INTO #clean
        FROM stg.PermitImport;

        -- log bad rows
        INSERT INTO stg.PermitImportRejected (ApplicationNumber, Reason)
        SELECT ApplicationNumber,
               CASE
                   WHEN ApplicationNumber IS NULL OR ApplicationNumber = '' THEN 'Missing application number'
                   WHEN ApplicantId IS NULL
                     OR NOT EXISTS (SELECT 1 FROM dbo.Applicant a WHERE a.ApplicantId = c.ApplicantId)
                                                                            THEN 'Unknown applicant'
                   WHEN Status NOT IN ('SUB','REV','APR','DEN')             THEN 'Invalid status'
                   WHEN FeeAmount IS NULL OR FeeAmount < 0                  THEN 'Invalid fee amount'
                   WHEN SubmittedOn IS NULL                                 THEN 'Invalid date'
               END
        FROM #clean c
        WHERE ApplicationNumber IS NULL OR ApplicationNumber = ''
           OR ApplicantId IS NULL
           OR NOT EXISTS (SELECT 1 FROM dbo.Applicant a WHERE a.ApplicantId = c.ApplicantId)
           OR Status NOT IN ('SUB','REV','APR','DEN')
           OR FeeAmount IS NULL OR FeeAmount < 0
           OR SubmittedOn IS NULL;

        DELETE c FROM #clean c
        WHERE ApplicationNumber IS NULL OR ApplicationNumber = ''
           OR ApplicantId IS NULL
           OR NOT EXISTS (SELECT 1 FROM dbo.Applicant a WHERE a.ApplicantId = c.ApplicantId)
           OR Status NOT IN ('SUB','REV','APR','DEN')
           OR FeeAmount IS NULL OR FeeAmount < 0
           OR SubmittedOn IS NULL;

        -- insert new, update status if it changed
        MERGE dbo.PermitApplication AS target
        USING #clean AS source
            ON target.ApplicationNumber = source.ApplicationNumber
        WHEN MATCHED AND target.Status <> source.Status THEN
            UPDATE SET target.Status = source.Status
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (ApplicationNumber, ApplicantId, County, Status, FeeAmount, SubmittedOn)
            VALUES (source.ApplicationNumber, source.ApplicantId, source.County,
                    source.Status, source.FeeAmount, source.SubmittedOn)
        OUTPUT $action INTO @Changes;

        COMMIT TRANSACTION;

        -- counts
        SELECT
            (SELECT COUNT(*) FROM @Changes WHERE MergeAction = 'INSERT') AS RowsInserted,
            (SELECT COUNT(*) FROM @Changes WHERE MergeAction = 'UPDATE') AS RowsUpdated,
            (SELECT COUNT(*) FROM stg.PermitImportRejected
              WHERE RejectedOn >= DATEADD(MINUTE, -5, SYSDATETIME()))    AS RowsRejected;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* check after the package runs
SELECT COUNT(*) AS StagedRows FROM stg.PermitImport;
SELECT * FROM dbo.PermitApplication WHERE ApplicationNumber LIKE 'PRM-1000%';
SELECT * FROM stg.PermitImportRejected;
*/
