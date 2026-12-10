-- Run against a disposable database containing schema.sql, seed.sql and queries.sql.
-- Successful write tests roll back. Rejected-case helper exists only for this test run.
SET NOCOUNT ON;
IF DB_NAME() NOT LIKE '%Test%' AND DB_NAME() NOT LIKE '%Check%'
    THROW 51998, 'Staff write tests require a disposable database named with Test or Check.', 1;
GO
CREATE OR ALTER PROCEDURE dbo.TestStaffReject @Sql nvarchar(max), @ExpectedError int
AS
BEGIN
    BEGIN TRY
        EXEC sys.sp_executesql @Sql;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> @ExpectedError THROW;
        PRINT CONCAT('PASS rejected ', @ExpectedError, ': ', ERROR_MESSAGE());
        RETURN;
    END CATCH;
    THROW 51999, 'Expected rejection did not occur.', 1;
END;
GO
EXEC dbo.StaffReviewQueue 41;
EXEC dbo.StaffReviewQueue 41, N'Sample', 1, 0;
EXEC dbo.StaffResult 41, 42;
EXEC dbo.StaffActivities 41, 1, 2;
EXEC dbo.StaffStatements 41, 1;
EXEC dbo.StaffStandards 41, 2;
EXEC dbo.StaffStandards 43, 2;
EXEC dbo.AdminUsers 43, N'', N'Investor', N'Active';
EXEC dbo.AdminCompanies 43;
EXEC dbo.AdminStocks 43, 1;
PRINT 'PASS all staff read procedures executed';

BEGIN TRANSACTION;
DECLARE @RulingId int, @ResultId int, @StatementId int, @StandardId int, @RuleId int, @UserId int, @SectorId int, @CompanyId int, @StockId int, @QuoteId int;
DECLARE @InitialAlerts int = (SELECT COUNT(*) FROM dbo.Alert);
EXEC dbo.ScholarRuling 41, 42, N'override', N'Fictional override with a sufficiently detailed justification.', @RulingId OUTPUT;
IF NOT EXISTS (SELECT 1 FROM dbo.Ruling WHERE ruling_id = @RulingId AND decision = N'Compliant') THROW 51990, 'Ruling was not appended.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE result_id = 42 AND status = N'Compliant' AND automated_outcome = N'Non-compliant') THROW 51990, 'Automated outcome was lost.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.Stock WHERE stock_id = 2 AND current_status = N'Compliant') THROW 51990, 'Latest stock status not updated.', 1;
IF (SELECT COUNT(*) FROM dbo.Alert) <> @InitialAlerts + 2 THROW 51990, 'Changed status did not alert both positive portfolios.', 1;
EXEC dbo.ScholarRuling 41, 2, N'review', N'Historical result review must preserve the current stock cache.';
IF NOT EXISTS (SELECT 1 FROM dbo.Stock WHERE stock_id = 2 AND current_status = N'Compliant') THROW 51990, 'Historical ruling changed the current stock cache.', 1;
EXEC dbo.ScholarRuling 41, 42, N'confirm', N'Confirming the preserved automated outcome of this sample.';
IF NOT EXISTS (SELECT 1 FROM dbo.Stock WHERE stock_id = 2 AND current_status = N'Non-compliant') THROW 51990, 'Confirm did not restore automated outcome.', 1;
EXEC dbo.ScholarRuling 41, 43, N'review', N'The sample remains under review pending further fictional evidence.';
EXEC dbo.ScholarRuling 41, 42, N'review', N'Reopen this previously confirmed fictional case for further review.';
DECLARE @Queue TABLE(result_id int,ticker nvarchar(16),company nvarchar(150),automated_outcome nvarchar(20),status nvarchar(20),evaluated_at datetime2(0),standard_name nvarchar(80),version nvarchar(30),failed_rules int,waiting_days int);
INSERT @Queue EXEC dbo.StaffReviewQueue @ActorId=41,@WaitingOnly=1,@IncludeSummary=0;
IF NOT EXISTS (SELECT 1 FROM @Queue WHERE result_id=42) THROW 51990, 'Reopened latest ruling is missing from the waiting queue.', 1;
EXEC dbo.ScholarManualScreen @ActorId=41,@StockId=1,@StatementId=41,@StandardId=2,@ResultId=@ResultId OUTPUT;
IF (SELECT COUNT(*) FROM dbo.Rule_Evaluation WHERE result_id = @ResultId) <> 4 THROW 51990, 'Manual screening missed evaluations.', 1;
IF (SELECT COUNT(*) FROM dbo.Compliance_Result_Activity WHERE result_id = @ResultId) <> 2 THROW 51990, 'Manual screening missed activity snapshots.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE result_id = @ResultId AND automated_outcome = N'Compliant' AND trigger_type = 'MANUAL') THROW 51990, 'Manual outcome incorrect.', 1;
EXEC dbo.ScholarManualScreen @ActorId=41,@StockId=2,@StatementId=42,@StandardId=2,@ResultId=@ResultId OUTPUT;
IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE result_id = @ResultId AND automated_outcome = N'Non-compliant') THROW 51990, 'Manual failed/prohibited outcome incorrect.', 1;
EXEC dbo.ScholarManualScreen @ActorId=41,@StockId=3,@StatementId=43,@StandardId=2,@ResultId=@ResultId OUTPUT;
IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE result_id = @ResultId AND automated_outcome = N'Under review') THROW 51990, 'Manual doubtful outcome incorrect.', 1;
EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd='20260630',@TotalAssets=1000,@TotalDebt=200,@CashDeposits=100,@LiquidAssets=300,@TotalRevenue=500,@NonCompliantIncome=10,
    @CorrectedFrom=41,@DebtRatio=20,@DepositRatio=10,@IncomeRatio=2,@LiquidityRatio=30,@StatementId=@StatementId OUTPUT;
IF NOT EXISTS (SELECT 1 FROM dbo.Financial_Statement WHERE statement_id = @StatementId AND version_no = 3 AND corrected_from = 41) THROW 51990, 'Correction version incorrect.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.Financial_Statement WHERE statement_id = 41 AND archived_at IS NOT NULL) THROW 51990, 'Prior statement not archived.', 1;
IF (SELECT COUNT(*) FROM dbo.Financial_Metric WHERE statement_id = @StatementId) <> 10 THROW 51990, 'Statement metrics incomplete.', 1;
EXEC dbo.ScholarVersionActivity 41,1,2,1,80,N'Doubtful','20261209';
IF (SELECT COUNT(*) FROM dbo.Company_Activity WHERE company_id = 1 AND standard_id = 2 AND version_no = 2) <> 2 THROW 51990, 'Activity snapshot not copied.', 1;
IF (SELECT SUM(revenue_share) FROM dbo.Company_Activity WHERE company_id = 1 AND standard_id = 2 AND version_no = 2) <> 100 THROW 51990, 'New snapshot share total incorrect.', 1;
DECLARE @Rows dbo.ActivitySnapshotInput;
INSERT @Rows VALUES (N'Fictional new production',N'Fictional new production description',70,N'Permitted'),
    (N'Fictional new services',N'Fictional new services description',30,N'Doubtful');
EXEC dbo.ScholarSaveActivitySnapshot 41,1,2,'20261209',@Rows;
IF (SELECT COUNT(*) FROM dbo.Company_Activity WHERE company_id = 1 AND standard_id = 2 AND version_no = 3) <> 2 THROW 51990, 'Full activity snapshot not saved.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.Business_Activity WHERE name = N'Fictional new production') THROW 51990, 'New activity definition missing.', 1;
EXEC dbo.ScholarNewStandard 41, N'Fictional test standard', N'1', @StandardId OUTPUT;
IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Standard WHERE standard_id = @StandardId AND active = 0) THROW 51990, 'New standard must be inactive.', 1;
EXEC dbo.ScholarAddRule 41, @StandardId, 7, '<=', 33, @RuleId OUTPUT;
EXEC dbo.AdminCreateUser 43,N'new.staff.test@example.invalid',N'Fictional Test Investor',N'Investor',N'Low',@UserId OUTPUT;
EXEC dbo.AdminEditUser 43,@UserId,N'Fictional Edited Investor',N'Investor',N'Suspended',NULL,N'edited.staff.test@example.invalid';
IF NOT EXISTS (SELECT 1 FROM dbo.[User] WHERE user_id = @UserId AND account_status = N'Suspended' AND email = N'edited.staff.test@example.invalid' AND password_hash = N'!NO-LOGIN-SYNTHETIC-METADATA!') THROW 51990, 'Metadata user update incorrect.', 1;
EXEC dbo.AdminAddSector 43,N'Fictional new sector',@SectorId OUTPUT;
EXEC dbo.AdminAddCompany 43,@SectorId,N'Fictional new company',@CompanyId OUTPUT;
EXEC dbo.AdminMergeSectors 43,@SectorId,1;
IF NOT EXISTS (SELECT 1 FROM dbo.Company WHERE company_id = @CompanyId AND sector_id = 1) THROW 51990, 'Sector merge did not move companies.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.Sector WHERE sector_id = @SectorId AND active = 0 AND merged_into_sector_id = 1) THROW 51990, 'Sector merge history missing.', 1;
EXEC dbo.AdminAddStock 43,@CompanyId,N'TESTNEW',@StockId OUTPUT;
IF NOT EXISTS (SELECT 1 FROM dbo.Stock WHERE stock_id = @StockId AND current_status = N'Under review') THROW 51990, 'New stock status incorrect.', 1;
EXEC dbo.AdminAddQuote 43,@StockId,12.2500,'20261210',N'Manual entry',@QuoteId OUTPUT;
IF NOT EXISTS (SELECT 1 FROM dbo.Price_Quote WHERE price_quote_id = @QuoteId AND price = 12.25) THROW 51990, 'New quote missing.', 1;
-- Zero raw figures are accepted exactly as the completed statement form allows.
EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd='20260331',@TotalAssets=0,@TotalDebt=0,@CashDeposits=0,@LiquidAssets=0,@TotalRevenue=0,@NonCompliantIncome=0,@StatementId=@StatementId OUTPUT;
IF (SELECT COUNT(*) FROM dbo.Financial_Metric WHERE statement_id = @StatementId) <> 6 THROW 51990, 'Raw-only zero statement was not stored.', 1;
ROLLBACK TRANSACTION;
PRINT 'PASS all staff writes and assertions; successful writes rolled back';

EXEC dbo.TestStaffReject N'EXEC dbo.StaffReviewQueue 1',51000;
EXEC dbo.TestStaffReject N'EXEC dbo.StaffReviewQueue 44',51000;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarRuling 43,42,N''override'',N''Sufficient fictional justification to test Admin boundary.''',51000;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminAddSector 41,N''Forbidden''',51000;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarRuling 41,42,N''invalid'',N''Sufficient fictional justification for validation.''',51002;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarRuling 41,42,N''review'',N''   too short   ''',51003;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarRuling 41,999999,N''review'',N''Sufficient fictional justification for validation.''',51001;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarManualScreen 41,1,42,2',51005;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarManualScreen 41,1,1,2',51005;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarManualScreen 41,1,41,1',51006;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarManualScreen 41,1,41,2,42',51007;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarAddStatement 41,1,''20260630'',1000,200,100,300,500,10,42',51015;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarAddStatement 41,1,''20260331'',1000,200,100,300,500,510',51012;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarAddStatement 41,1,''20260331'',1000,200,1100,300,500,10',51012;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd=''20260331'',@TotalAssets=1000,@TotalDebt=200,@CashDeposits=100,@LiquidAssets=300,@TotalRevenue=500,@NonCompliantIncome=10,@DebtRatio=101',51013;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarVersionActivity 41,1,2,1,79,N''Permitted'',''20261209''',51010;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarVersionActivity 41,1,2,1,80,N''Permitted'',''20200101''',51019;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarAddRule 41,2,7,''<='',33',51023;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminEditUser 43,1,N''Sample Investor'',N''Admin'',N''Active''',51029;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminEditUser 43,41,N''Sample Scholar'',N''Investor'',N''Active''',51030;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminEditUser 43,43,N''Sample Admin'',N''Admin'',N''Suspended''',51027;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminMergeSectors 43,1,1',51034;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminAddStock 43,1,N''BAD SPACE''',51035;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminAddQuote 43,1,-1,''20261210'',N''Fictional''',51036;
DECLARE @DuplicateEmail nvarchar(254) = (SELECT email FROM dbo.[User] WHERE user_id = 1), @Sql nvarchar(max);
SET @Sql = N'EXEC dbo.AdminCreateUser 43,N''' + REPLACE(@DuplicateEmail,'''','''''') + N''',N''Fictional duplicate'',N''Investor''';
EXEC dbo.TestStaffReject @Sql,2627;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminAddStock 43,1,N''1BAD''',51035;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminAddStock 43,1,N''BAD.TICK''',51035;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminAddQuote 43,1,12.123,''20261209'',N''Manual entry''',51036;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminAddQuote 43,1,12.12,''20261209'',N''Unsupported''',51036;
EXEC dbo.TestStaffReject N'EXEC dbo.AdminEditUser @ActorId=43,@UserId=44,@FullName=N''Fictional'',@Role=N''Investor'',@Status=N''Active'',@Email=N''bad email''',51025;
EXEC dbo.TestStaffReject N'EXEC dbo.ScholarAddStatement 41,1,''19991231'',0,0,0,0,0,0',51011;
EXEC dbo.TestStaffReject N'DECLARE @Rows dbo.ActivitySnapshotInput; INSERT @Rows VALUES(N''Bad'',N''Bad'',80,N''Permitted''); EXEC dbo.ScholarSaveActivitySnapshot 41,1,2,''20261209'',@Rows;',51010;
EXEC dbo.TestStaffReject N'DECLARE @Rows dbo.ActivitySnapshotInput; INSERT @Rows VALUES(N''Duplicate'',N''Duplicate'',50,N''Permitted''),(N''Duplicate'',N''Duplicate'',50,N''Permitted''); EXEC dbo.ScholarSaveActivitySnapshot 41,1,2,''20261209'',@Rows;',51038;
EXEC dbo.TestStaffReject N'BEGIN TRANSACTION; DECLARE @Id int; EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd=''20260331'',@TotalAssets=0,@TotalDebt=0,@CashDeposits=0,@LiquidAssets=0,@TotalRevenue=0,@NonCompliantIncome=0,@StatementId=@Id OUTPUT; EXEC dbo.ScholarManualScreen @ActorId=41,@StockId=1,@StatementId=@Id,@StandardId=2; ROLLBACK;',51009;
EXEC dbo.TestStaffReject N'BEGIN TRANSACTION; DECLARE @Id int; INSERT dbo.Compliance_Standard(name,version,active) VALUES(N''Fictional empty rule test'',N''1'',1); SET @Id=CONVERT(int,SCOPE_IDENTITY()); EXEC dbo.ScholarManualScreen @ActorId=41,@StockId=1,@StatementId=41,@StandardId=@Id; ROLLBACK;',51008;
EXEC dbo.TestStaffReject N'DECLARE @Rows dbo.ActivitySnapshotInput; INSERT @Rows SELECT name,N''Changed historic meaning'',100,N''Permitted'' FROM dbo.Business_Activity WHERE activity_id=1; EXEC dbo.ScholarSaveActivitySnapshot 41,1,2,''20261209'',@Rows;',51039;
SET @Sql = N'EXEC dbo.AdminEditUser @ActorId=43,@UserId=44,@FullName=N''Fictional duplicate'',@Role=N''Investor'',@Status=N''Suspended'',@Email=N''' + REPLACE(@DuplicateEmail,'''','''''') + N'''';
EXEC dbo.TestStaffReject @Sql,2627;
PRINT 'PASS 37 rejected cases';
DROP PROCEDURE dbo.TestStaffReject;
