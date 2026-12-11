-- PermitDemo procedures
USE PermitDemo;
GO

-- Approve or deny an application. Only REV (in review) can change.
-- Updates the status and writes a history row in one transaction.
CREATE OR ALTER PROCEDURE dbo.usp_UpdatePermitStatus
    @PermitApplicationId INT,
    @NewStatus           CHAR(3),
    @ChangedBy           NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @CurrentStatus CHAR(3);

        SELECT @CurrentStatus = Status
        FROM dbo.PermitApplication
        WHERE PermitApplicationId = @PermitApplicationId;

        IF @CurrentStatus IS NULL
            THROW 50001, 'Application not found.', 1;

        IF @CurrentStatus <> 'REV' OR @NewStatus NOT IN ('APR', 'DEN')
            THROW 50002, 'Only applications in review can be approved or denied.', 1;

        UPDATE dbo.PermitApplication
        SET Status = @NewStatus
        WHERE PermitApplicationId = @PermitApplicationId;

        INSERT INTO dbo.PermitStatusHistory (PermitApplicationId, OldStatus, NewStatus, ChangedBy, ChangedOn)
        VALUES (@PermitApplicationId, @CurrentStatus, @NewStatus, @ChangedBy, SYSDATETIME());

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;   -- send the original error back to the caller
    END CATCH
END;
GO

-- Used by the Permit Summary by County report (SSRS)
CREATE OR ALTER PROCEDURE rpt.usp_PermitSummaryByCounty
    @FromDate DATE,
    @ToDate   DATE
AS
BEGIN
    SET NOCOUNT ON;

    SELECT County,
           COUNT(*)                                        AS TotalApplications,
           SUM(CASE WHEN Status = 'APR' THEN 1 ELSE 0 END) AS Approved,
           SUM(CASE WHEN Status = 'DEN' THEN 1 ELSE 0 END) AS Denied,
           SUM(FeeAmount)                                  AS TotalFees
    FROM dbo.PermitApplication
    WHERE SubmittedOn >= @FromDate AND SubmittedOn <= @ToDate
    GROUP BY County
    ORDER BY County;
END;
GO

-- Tests

-- approve one that is in review
DECLARE @ReviewId INT = (SELECT MIN(PermitApplicationId) FROM dbo.PermitApplication WHERE Status = 'REV');
SELECT PermitApplicationId, Status FROM dbo.PermitApplication WHERE PermitApplicationId = @ReviewId;  -- before: REV
EXEC dbo.usp_UpdatePermitStatus @PermitApplicationId = @ReviewId, @NewStatus = 'APR', @ChangedBy = 'shreya';
SELECT PermitApplicationId, Status FROM dbo.PermitApplication WHERE PermitApplicationId = @ReviewId;  -- after: APR
SELECT * FROM dbo.PermitStatusHistory WHERE PermitApplicationId = @ReviewId;
GO

-- deny one that is already approved -> should fail with 50002
DECLARE @ApprovedId INT = (SELECT MAX(PermitApplicationId) FROM dbo.PermitApplication WHERE Status = 'APR');
EXEC dbo.usp_UpdatePermitStatus @PermitApplicationId = @ApprovedId, @NewStatus = 'DEN', @ChangedBy = 'shreya';
GO
-- should still be APR, no history row
DECLARE @ApprovedId INT = (SELECT MAX(PermitApplicationId) FROM dbo.PermitApplication WHERE Status = 'APR');
SELECT PermitApplicationId, Status FROM dbo.PermitApplication WHERE PermitApplicationId = @ApprovedId;
SELECT * FROM dbo.PermitStatusHistory WHERE PermitApplicationId = @ApprovedId;
GO

-- report proc
EXEC rpt.usp_PermitSummaryByCounty @FromDate = '2026-01-01', @ToDate = '2026-12-31';
