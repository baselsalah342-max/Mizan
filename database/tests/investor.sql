-- Mutating smoke tests: run ONLY on a fresh disposable schema+seed+queries database.
-- Never run this file on Mizan or the database selected for submission backup.
SET NOCOUNT ON;
IF DB_NAME() NOT LIKE N'%Check%' AND DB_NAME() NOT LIKE N'%Test%'
    THROW 51999,'Investor tests require a disposable database name containing Check or Test.',1;
GO
-- Every public/private read compiles and executes on the same seed used by the GUI mapping.
EXEC dbo.StockScreener;
EXEC dbo.StockScreener @Search=N'Nile',@SectorId=1,@Status=N'Compliant',@StandardId=2,@PageSize=5;
EXEC dbo.StockDetails @StockId=1;
EXEC dbo.StockDetails @StockId=1,@StandardId=1;
EXEC dbo.InvestorDashboard 1;
EXEC dbo.InvestorPortfolios 1;
EXEC dbo.InvestorPortfolioDetails 1,1;
EXEC dbo.InvestorAlerts 1,'open';
EXEC dbo.InvestorAlerts 1,'handled';
EXEC dbo.InvestorAlerts 1,'dismissed';
EXEC dbo.InvestorReports 1;
GO
DECLARE @Created TABLE(portfolio_id int);
INSERT @Created EXEC dbo.InvestorCreatePortfolio 1,N'Checked new portfolio';
IF NOT EXISTS(SELECT 1 FROM @Created c JOIN dbo.Portfolio p ON p.portfolio_id=c.portfolio_id
              WHERE p.owner_user_id=1 AND p.name=N'Checked new portfolio')
    THROW 51900,'Create portfolio did not persist owned data.',1;
IF EXISTS(SELECT 1 FROM @Created c JOIN dbo.Portfolio_Holding h ON h.portfolio_id=c.portfolio_id)
    THROW 51900,'New portfolio should be empty.',1;
PRINT 'PASS: owned empty portfolio creation';
GO
DECLARE @Trade TABLE(transaction_id int,holding_id int,quantity decimal(19,4),avg_purchase_price decimal(19,4));
INSERT @Trade EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',5,15,'2026-12-09T12:00:00';
IF NOT EXISTS(SELECT 1 FROM @Trade WHERE holding_id=1 AND quantity=20 AND avg_purchase_price=12)
 OR NOT EXISTS(SELECT 1 FROM dbo.Portfolio_Holding WHERE holding_id=1 AND quantity=20 AND avg_purchase_price=12 AND closed_at IS NULL)
    THROW 51900,'Weighted cost or returned trade state is wrong.',1;
DELETE @Trade;
INSERT @Trade EXEC dbo.InvestorRecordTransaction 1,1,1,'SELL',20,16,'2026-12-09T12:00:01';
IF NOT EXISTS(SELECT 1 FROM @Trade WHERE holding_id=1 AND quantity=0 AND avg_purchase_price=0)
 OR NOT EXISTS(SELECT 1 FROM dbo.Portfolio_Holding WHERE holding_id=1 AND quantity=0 AND closed_at='2026-12-09T12:00:01')
    THROW 51900,'Full sale must close the existing holding.',1;
DELETE @Trade;
INSERT @Trade EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',2,7,'2026-12-09T12:00:02';
IF NOT EXISTS(SELECT 1 FROM @Trade WHERE holding_id=1 AND quantity=2 AND avg_purchase_price=7)
 OR NOT EXISTS(SELECT 1 FROM dbo.Portfolio_Holding WHERE holding_id=1 AND quantity=2 AND avg_purchase_price=7 AND closed_at IS NULL)
    THROW 51900,'Reopen must retain holding identity and reset cost.',1;
DELETE @Trade;
INSERT @Trade EXEC dbo.InvestorRecordTransaction 1,1,3,'BUY',1,15,'2026-12-09T12:00:03';
IF NOT EXISTS(SELECT 1 FROM @Trade WHERE holding_id=42 AND quantity=16 AND avg_purchase_price=11.25)
    THROW 51900,'Under review BUY should update weighted cost.',1;
DELETE @Trade;
INSERT @Trade EXEC dbo.InvestorRecordTransaction 1,1,2,'SELL',1,15,'2026-12-09T12:00:04';
IF NOT EXISTS(SELECT 1 FROM @Trade WHERE holding_id=41 AND quantity=14 AND avg_purchase_price=11)
    THROW 51900,'Non-compliant SELL must remain allowed.',1;
DELETE @Trade;
INSERT @Trade EXEC dbo.InvestorRecordTransaction 1,1,4,'BUY',1,10,'2026-12-09T12:00:05';
IF NOT EXISTS(SELECT 1 FROM @Trade WHERE holding_id=43 AND quantity=1 AND avg_purchase_price=10)
    THROW 51900,'Closed seed holding should reopen.',1;
DELETE @Trade;
INSERT @Trade EXEC dbo.InvestorRecordTransaction 1,1,7,'BUY',1,10,'2026-12-09T12:00:06';
IF NOT EXISTS(SELECT 1 FROM @Trade t JOIN dbo.Portfolio_Holding h ON h.holding_id=t.holding_id
              WHERE h.portfolio_id=1 AND h.stock_id=7 AND h.quantity=1 AND h.avg_purchase_price=10)
    THROW 51900,'New holding should have its matching transaction.',1;
IF EXISTS(SELECT 1 FROM dbo.Portfolio_Holding h OUTER APPLY(
 SELECT SUM(CASE WHEN type='BUY' THEN quantity ELSE -quantity END) AS net_quantity
 FROM dbo.[Transaction] t WHERE t.holding_id=h.holding_id)tx WHERE h.quantity<>tx.net_quantity)
    THROW 51900,'Cached holdings disagree with transaction quantities.',1;
PRINT 'PASS: weighted BUY, full SELL, reopen, under-review BUY, non-compliant SELL, new holding, cached quantities';
GO
EXEC dbo.InvestorSetAlertState 1,1,'handled';
IF NOT EXISTS(SELECT 1 FROM dbo.Alert WHERE alert_id=1 AND state='handled' AND handled_at IS NOT NULL AND archived_at IS NULL)
    THROW 51900,'Handled state/timestamp is wrong.',1;
EXEC dbo.InvestorSetAlertState 1,41,'dismissed';
IF NOT EXISTS(SELECT 1 FROM dbo.Alert WHERE alert_id=41 AND state='dismissed' AND handled_at IS NULL AND dismissed_at IS NOT NULL AND archived_at IS NULL)
    THROW 51900,'Dismissed state/archive timestamp is wrong.',1;
PRINT 'PASS: handled and dismissed alerts preserve explicit timestamps';
GO
DECLARE @Reports TABLE(report_id int);
INSERT @Reports EXEC dbo.InvestorCreateReport 1,N'Compliance summary',N'Rules and activities',@PortfolioId=1;
INSERT @Reports EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only',@StockId=1;
INSERT @Reports EXEC dbo.InvestorCreateReport 1,N'Compliance summary',N'Rules and activities',@CompanyId=1;
IF (SELECT COUNT(*) FROM @Reports c JOIN dbo.Report r ON r.report_id=c.report_id WHERE r.requester_user_id=1)<>3
    THROW 51900,'All three report scopes should persist.',1;
DECLARE @ReportId int = (SELECT MIN(report_id) FROM @Reports);
EXEC dbo.InvestorReportData 1,@ReportId;
SET @ReportId=@ReportId+1;
EXEC dbo.InvestorReportData 1,@ReportId;
SET @ReportId=@ReportId+1;
EXEC dbo.InvestorReportData 1,@ReportId;
PRINT 'PASS: portfolio/stock/company report metadata and scoped data reads';
GO
BEGIN TRY
    EXEC dbo.InvestorPortfolios 44;
    THROW 51901,'Expected rejection: suspended investor.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51000 THROW;
    PRINT 'PASS reject: suspended investor';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorDashboard 41;
    THROW 51901,'Expected rejection: scholar is not investor.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51000 THROW;
    PRINT 'PASS reject: scholar is not investor';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorAlerts NULL;
    THROW 51901,'Expected rejection: missing investor.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51000 THROW;
    PRINT 'PASS reject: missing investor';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorPortfolioDetails 1,2;
    THROW 51901,'Expected rejection: foreign portfolio read.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51005 THROW;
    PRINT 'PASS reject: foreign portfolio read';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,2,1,'BUY',1,10,'2026-12-09';
    THROW 51901,'Expected rejection: foreign portfolio write.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51005 THROW;
    PRINT 'PASS reject: foreign portfolio write';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,NULL,1,10,'2026-12-09';
    THROW 51901,'Expected rejection: null transaction type.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51008 THROW;
    PRINT 'PASS reject: null transaction type';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'NO',1,10,'2026-12-09';
    THROW 51901,'Expected rejection: invalid transaction type.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51008 THROW;
    PRINT 'PASS reject: invalid transaction type';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',NULL,10,'2026-12-09';
    THROW 51901,'Expected rejection: null quantity.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51009 THROW;
    PRINT 'PASS reject: null quantity';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',0,10,'2026-12-09';
    THROW 51901,'Expected rejection: zero quantity.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51009 THROW;
    PRINT 'PASS reject: zero quantity';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',-1,10,'2026-12-09';
    THROW 51901,'Expected rejection: negative quantity.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51009 THROW;
    PRINT 'PASS reject: negative quantity';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',1,NULL,'2026-12-09';
    THROW 51901,'Expected rejection: null price.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51009 THROW;
    PRINT 'PASS reject: null price';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',1,10,NULL;
    THROW 51901,'Expected rejection: null transaction date.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51010 THROW;
    PRINT 'PASS reject: null transaction date';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',1,10,'2100-01-01';
    THROW 51901,'Expected rejection: future transaction.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51010 THROW;
    PRINT 'PASS reject: future transaction';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',1,10,'2026-12-01';
    THROW 51901,'Expected rejection: backdated transaction.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51011 THROW;
    PRINT 'PASS reject: backdated transaction';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',1,10,'2000-01-01';
    THROW 51901,'Expected rejection: before portfolio creation.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51011 THROW;
    PRINT 'PASS reject: before portfolio creation';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,2,'BUY',1,10,'2026-12-09T12:00:07';
    THROW 51901,'Expected rejection: noncompliant addition.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51012 THROW;
    PRINT 'PASS reject: noncompliant addition';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,1,'SELL',999,10,'2026-12-09T12:00:07';
    THROW 51901,'Expected rejection: oversell.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51013 THROW;
    PRINT 'PASS reject: oversell';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,9999,'BUY',1,10,'2026-12-09T12:00:07';
    THROW 51901,'Expected rejection: unknown stock.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51004 THROW;
    PRINT 'PASS reject: unknown stock';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreatePortfolio 1,N' ';
    THROW 51901,'Expected rejection: empty portfolio name.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51006 THROW;
    PRINT 'PASS reject: empty portfolio name';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreatePortfolio 1,N'Checked new portfolio';
    THROW 51901,'Expected rejection: duplicate portfolio name.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51007 THROW;
    PRINT 'PASS reject: duplicate portfolio name';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorSetAlertState 1,1,'dismissed';
    THROW 51901,'Expected rejection: alert already handled.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51015 THROW;
    PRINT 'PASS reject: alert already handled';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorSetAlertState 2,42,'handled';
    THROW 51901,'Expected rejection: foreign open alert.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51015 THROW;
    PRINT 'PASS reject: foreign open alert';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorSetAlertState 1,42,'open';
    THROW 51901,'Expected rejection: invalid alert transition.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51014 THROW;
    PRINT 'PASS reject: invalid alert transition';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorAlerts 1,'invalid';
    THROW 51901,'Expected rejection: unknown alert filter.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51014 THROW;
    PRINT 'PASS reject: unknown alert filter';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Unknown',N'Summary only',@StockId=1;
    THROW 51901,'Expected rejection: invalid report type.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51016 THROW;
    PRINT 'PASS reject: invalid report type';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Unknown',@StockId=1;
    THROW 51901,'Expected rejection: invalid report include.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51017 THROW;
    PRINT 'PASS reject: invalid report include';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only';
    THROW 51901,'Expected rejection: report no scope.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51018 THROW;
    PRINT 'PASS reject: report no scope';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only',@PortfolioId=1,@StockId=1;
    THROW 51901,'Expected rejection: report portfolio and stock.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51018 THROW;
    PRINT 'PASS reject: report portfolio and stock';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only',@PortfolioId=1,@CompanyId=1;
    THROW 51901,'Expected rejection: report portfolio and company.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51018 THROW;
    PRINT 'PASS reject: report portfolio and company';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only',@StockId=1,@CompanyId=1;
    THROW 51901,'Expected rejection: report stock and company.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51018 THROW;
    PRINT 'PASS reject: report stock and company';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only',@PortfolioId=1,@StockId=1,@CompanyId=1;
    THROW 51901,'Expected rejection: report all scopes.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51018 THROW;
    PRINT 'PASS reject: report all scopes';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only',@PortfolioId=2;
    THROW 51901,'Expected rejection: foreign report portfolio.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51005 THROW;
    PRINT 'PASS reject: foreign report portfolio';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only',@StockId=9999;
    THROW 51901,'Expected rejection: unknown report stock.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51004 THROW;
    PRINT 'PASS reject: unknown report stock';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorCreateReport 1,N'Stock detail',N'Summary only',@CompanyId=9999;
    THROW 51901,'Expected rejection: unknown report company.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51019 THROW;
    PRINT 'PASS reject: unknown report company';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.InvestorReportData 2,1;
    THROW 51901,'Expected rejection: foreign report read.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51020 THROW;
    PRINT 'PASS reject: foreign report read';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.StockScreener @Page=0;
    THROW 51901,'Expected rejection: invalid screener page.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51001 THROW;
    PRINT 'PASS reject: invalid screener page';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.StockScreener @Status=N'Unknown';
    THROW 51901,'Expected rejection: invalid screener state.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51002 THROW;
    PRINT 'PASS reject: invalid screener state';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.StockScreener @StandardId=9999;
    THROW 51901,'Expected rejection: unknown screener standard.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51003 THROW;
    PRINT 'PASS reject: unknown screener standard';
END CATCH;
GO
BEGIN TRY
    EXEC dbo.StockDetails @StockId=9999;
    THROW 51901,'Expected rejection: unknown detail stock.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51004 THROW;
    PRINT 'PASS reject: unknown detail stock';
END CATCH;
GO
IF (SELECT quantity FROM dbo.Portfolio_Holding WHERE holding_id=1)<>2
 OR (SELECT COUNT(*) FROM dbo.[Transaction] WHERE portfolio_id=1 AND transacted_at>='2026-12-09')<>7
    THROW 51902,'Rejected transactions changed holdings or inserted rows.',1;
PRINT 'PASS: rejected writes leave data unchanged';
PRINT 'Investor tests complete: 39 rejected cases plus asserted positive flows.';
