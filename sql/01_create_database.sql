-- PermitDemo database: tables, constraints and generated sample data
USE master;
GO
IF DB_ID('PermitDemo') IS NOT NULL
BEGIN
    ALTER DATABASE PermitDemo SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE PermitDemo;
END
GO
CREATE DATABASE PermitDemo;
GO
USE PermitDemo;
GO
CREATE SCHEMA stg;   -- staging tables for the SSIS load
GO
CREATE SCHEMA rpt;   -- report procedures for SSRS
GO

-- Tables
CREATE TABLE dbo.Applicant (
    ApplicantId  INT IDENTITY(1,1) PRIMARY KEY,
    FirstName    NVARCHAR(50)  NOT NULL,
    LastName     NVARCHAR(50)  NOT NULL,
    Email        NVARCHAR(254) NULL
);

CREATE TABLE dbo.PermitApplication (
    PermitApplicationId INT IDENTITY(1,1) PRIMARY KEY,
    ApplicationNumber   VARCHAR(20)   NOT NULL UNIQUE,
    ApplicantId         INT           NOT NULL
        REFERENCES dbo.Applicant (ApplicantId),
    County              NVARCHAR(50)  NOT NULL,
    Status              CHAR(3)       NOT NULL DEFAULT 'SUB',  -- SUB, REV, APR, DEN
    FeeAmount           DECIMAL(9,2)  NOT NULL CHECK (FeeAmount >= 0),
    SubmittedOn         DATE          NOT NULL
);

-- Every status change is recorded for auditing
CREATE TABLE dbo.PermitStatusHistory (
    HistoryId           INT IDENTITY(1,1) PRIMARY KEY,
    PermitApplicationId INT NOT NULL
        REFERENCES dbo.PermitApplication (PermitApplicationId),
    OldStatus           CHAR(3)       NOT NULL,
    NewStatus           CHAR(3)       NOT NULL,
    ChangedBy           NVARCHAR(100) NOT NULL,
    ChangedOn           DATETIME2     NOT NULL
);

-- Staging table for the SSIS load
CREATE TABLE stg.PermitImport (
    ApplicationNumber VARCHAR(20)   NOT NULL,
    ApplicantId       INT           NOT NULL,
    County            NVARCHAR(50)  NOT NULL,
    Status            CHAR(3)       NOT NULL,
    FeeAmount         DECIMAL(9,2)  NOT NULL,
    SubmittedOn       DATE          NOT NULL
);
GO

-- Sample data: 2000 applicants, 50000 applications
SET NOCOUNT ON;

;WITH n AS (
    SELECT TOP (50000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
    FROM sys.all_objects a CROSS JOIN sys.all_objects b
)
SELECT i INTO #n FROM n;

INSERT INTO dbo.Applicant (FirstName, LastName, Email)
SELECT CHOOSE(1 + i % 8, 'Alex','Jordan','Taylor','Morgan','Casey','Riley','Avery','Quinn'),
       CHOOSE(1 + (i / 8) % 10, 'Anderson','Brooks','Carter','Diaz','Ellis','Foster','Garcia','Hughes','Jensen','Miller'),
       CONCAT('applicant', i, '@example.com')
FROM #n WHERE i <= 2000;

INSERT INTO dbo.PermitApplication (ApplicationNumber, ApplicantId, County, Status, FeeAmount, SubmittedOn)
SELECT CONCAT('PRM-', RIGHT(CONCAT('000000', i), 6)),
       1 + i % 2000,
       CHOOSE(1 + i % 8, 'Polk','Story','Dallas','Linn','Scott','Johnson','Warren','Marion'),
       CHOOSE(1 + (i / 3) % 4, 'SUB','REV','APR','DEN'),
       25 + (i % 20) * 10,
       DATEADD(DAY, -(i % 700), CAST('2026-12-01' AS DATE))
FROM #n;

DROP TABLE #n;

SELECT COUNT(*) AS Applicants FROM dbo.Applicant;
SELECT COUNT(*) AS Applications FROM dbo.PermitApplication;
SELECT TOP (10) * FROM dbo.PermitApplication;
