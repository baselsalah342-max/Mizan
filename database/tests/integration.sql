-- Cross-workspace smoke checks. Run on a FRESH disposable schema+seed+queries
-- database. The submission database must never run write tests.
SET NOCOUNT ON;
IF DB_NAME() NOT LIKE N'%Check%' AND DB_NAME() NOT LIKE N'%Test%'
    THROW 51999,'Integration tests require a disposable database.',1;

DECLARE @BeforeAlerts int=(SELECT COUNT(*) FROM dbo.Alert), @RulingId int,
    @TradeAt datetime2(0)=DATEADD(second,-5,SYSUTCDATETIME()), @ResultId int;
-- Seed stock2 has two positive holdings. An override changes their future BUY policy.
EXEC dbo.ScholarRuling 41,42,N'override',N'Classroom override for the integrated portfolio and alert check.',@RulingId OUTPUT;
IF (SELECT current_status FROM dbo.Stock WHERE stock_id=2)<>N'Compliant'
 OR (SELECT COUNT(*) FROM dbo.Alert)<>@BeforeAlerts+2
    THROW 51910,'Override did not update stock status and both portfolio alerts.',1;
DECLARE @BeforeQuantity decimal(19,4)=(SELECT quantity FROM dbo.Portfolio_Holding WHERE holding_id=41);
EXEC dbo.InvestorRecordTransaction 1,1,2,'BUY',2,20,@TradeAt;
IF (SELECT quantity FROM dbo.Portfolio_Holding WHERE holding_id=41)<>@BeforeQuantity+2
    THROW 51911,'An overridden compliant stock should permit a purchase.',1;
EXEC dbo.ScholarRuling 41,42,N'confirm',N'Classroom confirmation reinstates the automated non-compliant decision.',@RulingId OUTPUT;
IF (SELECT current_status FROM dbo.Stock WHERE stock_id=2)<>N'Non-compliant'
 OR (SELECT COUNT(*) FROM dbo.Alert)<>@BeforeAlerts+4
    THROW 51912,'Confirmation did not restore the automated outcome and alerts.',1;
BEGIN TRY
    EXEC dbo.InvestorRecordTransaction 1,1,2,'BUY',1,20,@TradeAt;
    THROW 51913,'A non-compliant purchase was accepted after a ruling.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>51012 THROW;
    PRINT 'PASS: ruling changes immediately enforce the Investor BUY policy.';
END CATCH;
EXEC dbo.InvestorRecordTransaction 1,1,2,'SELL',1,20,@TradeAt;
IF (SELECT quantity FROM dbo.Portfolio_Holding WHERE holding_id=41)<>@BeforeQuantity+1
    THROW 51914,'Selling a downgraded holding must remain available.',1;

EXEC dbo.ScholarManualScreen 41,2,42,2,NULL,@ResultId OUTPUT;
IF NOT EXISTS(SELECT 1 FROM dbo.Compliance_Result WHERE result_id=@ResultId AND stock_id=2
    AND statement_id=42 AND standard_id=2 AND automated_outcome=N'Non-compliant' AND status=N'Non-compliant')
 OR (SELECT COUNT(*) FROM dbo.Rule_Evaluation WHERE result_id=@ResultId)<>4
 OR (SELECT COUNT(*) FROM dbo.Compliance_Result_Activity WHERE result_id=@ResultId)<>2
    THROW 51915,'Manual screening did not preserve complete inputs and evaluations.',1;
SET @BeforeAlerts=(SELECT COUNT(*) FROM dbo.Alert);
EXEC dbo.ScholarRuling 41,42,N'override',N'Retrospective classroom ruling preserves the newer screening as current.',@RulingId OUTPUT;
IF (SELECT current_status FROM dbo.Stock WHERE stock_id=2)<>N'Non-compliant'
 OR (SELECT COUNT(*) FROM dbo.Alert)<>@BeforeAlerts
    THROW 51916,'A ruling on history must not replace the latest stock status.',1;
PRINT 'PASS: override/confirm alerts, allowed BUY, rejected BUY, allowed SELL, manual snapshot and historical ruling isolation.';
