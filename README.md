# SQL Server / SSRS / SSIS / Accessibility samples

Small samples I put together to show the kind of SQL, reporting and accessibility work I do day to day.
It's a made-up permit application system (applicants submit permits, staff approve or deny them, managers get a summary report).
None of this is from an employer or client and all the data is generated.

Built with SQL Server 2022 Developer, SSMS, Visual Studio 2022 (SSIS + Reporting Services projects), Chrome, axe DevTools and NVDA.

Portfolio page: https://shreyareddy-adulla.github.io/sql-reporting-accessibility-samples/

## Folders

- `sql/` - database, stored procedures, index tuning
- `ssrs/PermitReports/` - Permit Summary by County report
- `ssis/PermitETL/` - package that loads a CSV into staging and merges it
- `accessibility/` - search form built to WCAG 2.1 AA
- `screenshots/` - everything running

## Database

`sql/01_create_database.sql` creates the tables (Applicant, PermitApplication, PermitStatusHistory) with PK/FK, unique and check constraints, plus `stg` and `rpt` schemas. It loads 2000 applicants and 50000 applications so the tuning numbers mean something.

![database](screenshots/01-database-created.png)

## Stored procedures

`sql/02_stored_procedures.sql`

- `dbo.usp_UpdatePermitStatus` - approve/deny. Only applications in review (REV) can change. Status update and history insert are in one transaction with TRY/CATCH, so if anything fails nothing is saved. Invalid changes throw error 50002.
- `rpt.usp_PermitSummaryByCounty` - totals by county for a date range, used by the SSRS report.

![valid change](screenshots/02-results.png)
![error 50002](screenshots/02-business-rule-error.png)

## Index tuning

`sql/03_tuning_demo.sql`

The search query filters on Status and County and sorts by SubmittedOn DESC. Without an index it does a clustered index scan plus a sort. I added:

```sql
CREATE NONCLUSTERED INDEX IX_PermitApplication_Status_County
    ON dbo.PermitApplication (Status, County, SubmittedOn DESC)
    INCLUDE (ApplicationNumber, FeeAmount);
```

After that it's an index seek with no sort and no key lookup. Logical reads went from 343 to 16.

Also in the file: `WHERE YEAR(SubmittedOn) = 2026` vs a date range. Same count (24085), but the YEAR() version scans (225 reads) and the range seeks (111 reads).

![plans](screenshots/03-before-after-plan.png)
![logical reads](screenshots/03-logical-reads.png)
![sargable](screenshots/03-sargable.png)

## SSRS report

`ssrs/PermitReports/` - Permit Summary by County. Dataset is the `rpt.usp_PermitSummaryByCounty` proc, with From Date / To Date parameters, currency formatting and a total row.

![report design](screenshots/04-ssrs-design.png)
![report preview](screenshots/04-ssrs-preview.png)

## SSIS package

`ssis/PermitETL/` with the SQL objects in `ssis/05_ssis_setup.sql` and the test file `ssis/permit_import.csv`.

1. Execute SQL Task - truncate `stg.PermitImport`
2. Data Flow - Flat File Source to OLE DB Destination (25 rows)
3. Execute SQL Task - `EXEC stg.usp_MergePermitImport`

The staging table is all varchar so the file always loads. The proc does the conversion with TRY_CONVERT, writes bad rows to `stg.PermitImportRejected` with a reason, then MERGEs - inserts new applications and updates status only when it changed.

![control flow](screenshots/05-ssis-control-flow.png)
![data flow](screenshots/05-ssis-data-flow.png)
![result](screenshots/05-ssis-result.png)

## Accessibility

`accessibility/accessible-form.html` ([live version](https://shreyareddy-adulla.github.io/sql-reporting-accessibility-samples/accessibility/accessible-form.html) - try Smith1 or Jensen)

- labels on every input, hint linked with aria-describedby
- on error: message linked to the field, aria-invalid, focus goes back to the field (not just a red border)
- radio buttons in a fieldset/legend
- result count announced through a role="status" live region
- results table has a caption and th scope

Testing:
- axe DevTools (WCAG 2.1 AA): 0 issues
- deleted the label in DevTools and re-scanned to make sure axe catches it - it flags "Form elements must have labels" as critical
- NVDA with Speech Viewer: reads the label, hint, "invalid entry" and the error text
- keyboard only

![axe 0 issues](screenshots/06-axe-zero-issues.png)
![axe violation](screenshots/06-axe-violation-found.png)
![error state](screenshots/06-error-state.png)
![NVDA](screenshots/06-screenreader.png)

## Running it

1. Run the scripts in `sql/` in order, then `ssis/05_ssis_setup.sql`.
2. Open `ssis/PermitETL/PermitETL.slnx`, point the PermitCsv connection to your copy of `permit_import.csv`, run.
3. Open `ssrs/PermitReports/PermitReports.slnx` and preview the report.

Connections use localhost with Windows auth.
