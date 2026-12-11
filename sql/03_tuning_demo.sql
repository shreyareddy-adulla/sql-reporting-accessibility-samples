-- Search screen query: compare plan and logical reads before/after the index
-- (turn on Include Actual Execution Plan)
USE PermitDemo;
GO
DROP INDEX IF EXISTS IX_PermitApplication_Status_County ON dbo.PermitApplication;
GO
SET STATISTICS IO ON;
GO

-- before
SELECT ApplicationNumber, County, Status, FeeAmount, SubmittedOn
FROM dbo.PermitApplication
WHERE Status = 'REV' AND County = 'Polk'
ORDER BY SubmittedOn DESC;
GO

-- after: covering index
CREATE NONCLUSTERED INDEX IX_PermitApplication_Status_County
    ON dbo.PermitApplication (Status, County, SubmittedOn DESC)
    INCLUDE (ApplicationNumber, FeeAmount);
GO

SELECT ApplicationNumber, County, Status, FeeAmount, SubmittedOn
FROM dbo.PermitApplication
WHERE Status = 'REV' AND County = 'Polk'
ORDER BY SubmittedOn DESC;
GO

-- YEAR() vs date range
CREATE NONCLUSTERED INDEX IX_PermitApplication_SubmittedOn
    ON dbo.PermitApplication (SubmittedOn) INCLUDE (County, Status, FeeAmount);
GO
-- scan (function on the column)
SELECT COUNT(*) FROM dbo.PermitApplication WHERE YEAR(SubmittedOn) = 2026;
-- seek
SELECT COUNT(*) FROM dbo.PermitApplication WHERE SubmittedOn >= '2026-01-01' AND SubmittedOn < '2027-01-01';
GO
SET STATISTICS IO OFF;
GO
