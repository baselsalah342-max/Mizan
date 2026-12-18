-- Run only against a fresh disposable database.
IF DB_NAME() NOT LIKE N'%Test%' AND DB_NAME() NOT LIKE N'%Verification%'
    THROW 51999, 'Automation tests require a disposable database.', 1;
SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;
DECLARE @Quoted int, @Unquoted int, @Statement int, @Corrected int, @OldPeriod int,
        @Screened int, @Skipped int, @Note nvarchar(400), @Now datetime2(0)=SYSUTCDATETIME();
EXEC dbo.AdminAddStock 43,1,N'AUTOCHECK',@Quoted OUTPUT;
EXEC dbo.AdminAddStock 43,1,N'NOQUOTE',@Unquoted OUTPUT;
DECLARE @QuoteAt datetime2(0)=DATEADD(second,-2,@Now);
EXEC dbo.AdminAddQuote 43,@Quoted,30.00,@QuoteAt,N'Manual entry';

EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd='20260930',
    @TotalAssets=1000,@TotalDebt=600,@CashDeposits=50,@LiquidAssets=200,@TotalRevenue=500,@NonCompliantIncome=10,
    @DebtRatio=60,@DepositRatio=5,@IncomeRatio=2,@LiquidityRatio=20,@StatementId=@Statement OUTPUT,
    @ScreenedCount=@Screened OUTPUT,@SkippedCount=@Skipped OUTPUT,@ScreeningNote=@Note OUTPUT;
IF @Screened<>2 OR @Skipped<>1 OR @Note NOT LIKE N'%NOQUOTE%'
    THROW 51980,'Expected two automated listings and one skipped quote.',1;
IF (SELECT COUNT(*) FROM dbo.Compliance_Result WHERE statement_id=@Statement AND trigger_type='AUTO'
    AND triggered_by_user_id IS NULL AND stock_id IN (1,@Quoted) AND status=N'Non-compliant')<>2
    THROW 51981,'Statement save did not persist the expected automatic results.',1;
IF EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE statement_id=@Statement AND stock_id=@Unquoted)
    THROW 51982,'A listing with a missing quote was screened.',1;
IF (SELECT COUNT(*) FROM dbo.Rule_Evaluation e JOIN dbo.Compliance_Result r ON r.result_id=e.result_id
    WHERE r.statement_id=@Statement)<>8
    OR (SELECT COUNT(*) FROM dbo.Compliance_Result_Activity a JOIN dbo.Compliance_Result r ON r.result_id=a.result_id
        WHERE r.statement_id=@Statement)<>4
    THROW 51983,'Automatic screenings must retain both rule and activity snapshots.',1;
IF NOT EXISTS (SELECT 1 FROM dbo.Alert a JOIN dbo.Compliance_Result r ON r.result_id=a.result_id
    WHERE r.statement_id=@Statement AND r.stock_id=1 AND a.recipient_user_id=1
        AND a.previous_status=N'Compliant' AND a.new_status=N'Non-compliant')
    THROW 51984,'Automatic screening did not alert the holder after a status change.',1;

EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd='20260930',
    @TotalAssets=1000,@TotalDebt=100,@CashDeposits=50,@LiquidAssets=200,@TotalRevenue=500,@NonCompliantIncome=10,
    @CorrectedFrom=@Statement,@DebtRatio=10,@DepositRatio=5,@IncomeRatio=2,@LiquidityRatio=20,
    @StatementId=@Corrected OUTPUT,@ScreenedCount=@Screened OUTPUT,@SkippedCount=@Skipped OUTPUT;
IF @Screened<>2 OR @Skipped<>1
    OR NOT EXISTS (SELECT 1 FROM dbo.Financial_Statement WHERE statement_id=@Statement AND archived_at IS NOT NULL)
    OR NOT EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE statement_id=@Corrected AND stock_id=1
                   AND status=N'Compliant' AND trigger_type='AUTO')
    THROW 51985,'Correction did not keep history and create new automatic results.',1;

EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd='20260331',
    @TotalAssets=1000,@TotalDebt=800,@CashDeposits=50,@LiquidAssets=200,@TotalRevenue=500,@NonCompliantIncome=10,
    @DebtRatio=80,@DepositRatio=5,@IncomeRatio=2,@LiquidityRatio=20,@StatementId=@OldPeriod OUTPUT,
    @ScreenedCount=@Screened OUTPUT,@SkippedCount=@Skipped OUTPUT;
IF @Screened<>0 OR @Skipped<>3 OR EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE statement_id=@OldPeriod)
    OR NOT EXISTS (SELECT 1 FROM dbo.Stock WHERE stock_id=1 AND current_status=N'Compliant')
    THROW 51986,'An older period changed current screening.',1;

-- Saving missing metrics remains valid and reports the skipped listings accurately.
EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd='20261031',
    @TotalAssets=1000,@TotalDebt=100,@CashDeposits=50,@LiquidAssets=200,@TotalRevenue=500,@NonCompliantIncome=10,
    @StatementId=@Statement OUTPUT,@ScreenedCount=@Screened OUTPUT,@SkippedCount=@Skipped OUTPUT,@ScreeningNote=@Note OUTPUT;
IF @Screened<>0 OR @Skipped<>3 OR @Note NOT LIKE N'%missing a required supplied screening metric%'
    THROW 51987,'Missing metrics were not surfaced as skipped listings.',1;
ROLLBACK;
PRINT 'PASS: automatic screening on save and correction, snapshots, affected-holder alert, missing inputs and historical period';

BEGIN TRANSACTION;
DECLARE @Time datetime2(0)=SYSUTCDATETIME(), @Due int, @Pending int, @Other int, @ArchiveTime datetime2(0);
INSERT dbo.Alert(recipient_user_id,result_id,state,created_at,previous_status,new_status,dismissed_at,portfolio_id)
VALUES(1,1,'dismissed',DATEADD(day,-35,@Time),N'Under review',N'Compliant',DATEADD(day,-30,@Time),1);
SET @Due=CONVERT(int,SCOPE_IDENTITY());
INSERT dbo.Alert(recipient_user_id,result_id,state,created_at,previous_status,new_status,dismissed_at,portfolio_id)
VALUES(1,1,'dismissed',DATEADD(day,-35,@Time),N'Under review',N'Compliant',DATEADD(second,60,DATEADD(day,-30,@Time)),1);
SET @Pending=CONVERT(int,SCOPE_IDENTITY());
INSERT dbo.Alert(recipient_user_id,result_id,state,created_at,previous_status,new_status,dismissed_at,portfolio_id)
VALUES(2,2,'dismissed',DATEADD(day,-35,@Time),N'Under review',N'Compliant',DATEADD(day,-31,@Time),2);
SET @Other=CONVERT(int,SCOPE_IDENTITY());

EXEC dbo.ArchiveDismissedAlerts @InvestorId=1;
SELECT @ArchiveTime=archived_at FROM dbo.Alert WHERE alert_id=@Due;
IF @ArchiveTime IS NULL OR EXISTS (SELECT 1 FROM dbo.Alert WHERE alert_id IN (@Pending,@Other) AND archived_at IS NOT NULL)
    THROW 51988,'Retention boundary or investor scoping is incorrect.',1;

EXEC dbo.InvestorSetAlertState 1,@Due,'dismissed';
EXEC dbo.ArchiveDismissedAlerts;
IF NOT EXISTS(SELECT 1 FROM dbo.Alert WHERE alert_id=@Due AND archived_at=@ArchiveTime AND dismissed_at=DATEADD(day,-30,@Time))
    OR NOT EXISTS(SELECT 1 FROM dbo.Alert WHERE alert_id=@Other AND archived_at IS NOT NULL)
    OR EXISTS(SELECT 1 FROM dbo.Alert WHERE alert_id=@Pending AND archived_at IS NOT NULL)
    THROW 51989,'Archiving or a repeated dismissal changed the original timestamps.',1;
ROLLBACK;
PRINT 'PASS: 30-day boundary, recent alerts retained, scoped catch-up and idempotent archive';
