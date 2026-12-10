-- Safe on the pristine and restored seed databases: no writes or test helpers.
SET NOCOUNT ON;
IF (SELECT COUNT(*) FROM sys.procedures WHERE schema_id=SCHEMA_ID(N'dbo'))<>36
    THROW 51920,'Expected the 36 installed application and role-check procedures.',1;
IF TYPE_ID(N'dbo.ActivitySnapshotInput') IS NULL
    THROW 51921,'Activity snapshot parameter type is missing.',1;
EXEC dbo.StockScreener @Search=N'Nile',@StandardId=2;
EXEC dbo.StockDetails 1;
EXEC dbo.InvestorDashboard 1;
EXEC dbo.InvestorPortfolios 1;
EXEC dbo.InvestorPortfolioDetails 1,1;
EXEC dbo.InvestorAlerts 1,'open';
EXEC dbo.InvestorReports 1;
EXEC dbo.InvestorReportData 1,1;
EXEC dbo.StaffReviewQueue 41;
EXEC dbo.StaffResult 41,42;
EXEC dbo.StaffActivities 41,1,2;
EXEC dbo.StaffStatements 41,1;
EXEC dbo.StaffStandards 41,2;
EXEC dbo.StaffStandards 43,2;
EXEC dbo.AdminUsers 43;
EXEC dbo.AdminCompanies 43;
EXEC dbo.AdminStocks 43,1;
PRINT 'PASS: 36 procedures installed; every screen read procedure executed.';
