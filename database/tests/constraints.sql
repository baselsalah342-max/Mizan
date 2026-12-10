-- Run only on a disposable seeded database. Failed inserts may advance identities.
SET NOCOUNT ON;
IF DB_NAME() NOT LIKE N'%Check%' AND DB_NAME() NOT LIKE N'%Test%'
    THROW 51999,'Constraint tests require a disposable database.',1;
GO
CREATE PROCEDURE #ExpectConstraintError @Sql nvarchar(max), @ExpectedError int
AS
BEGIN
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC sys.sp_executesql @Sql;
        ROLLBACK TRANSACTION;
        THROW 51999, 'Expected a constraint rejection, but the statement succeeded.', 1;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER()<>@ExpectedError THROW;
        PRINT CONCAT('PASS: expected SQL error ',@ExpectedError);
    END CATCH;
END;
GO
EXEC #ExpectConstraintError N'
 INSERT dbo.Report(requester_user_id,report_type,filter_parameters,portfolio_id,stock_id)
 VALUES(1,N''Compliance summary'',N''Summary only'',1,1);',547;
EXEC #ExpectConstraintError N'
 INSERT dbo.Report(requester_user_id,report_type,filter_parameters)
 VALUES(1,N''Compliance summary'',N''Summary only'');',547;
EXEC #ExpectConstraintError N'
 INSERT dbo.[User](email,password_hash,role,full_name)
 SELECT email,N''UNUSABLE-DEMO-PLACEHOLDER'',N''Investor'',N''Duplicate sample''
 FROM dbo.[User] WHERE user_id=1;',2627;
EXEC #ExpectConstraintError N'
 INSERT dbo.Stock(company_id,ticker)
 SELECT company_id,ticker FROM dbo.Stock WHERE stock_id=1;',2627;
EXEC #ExpectConstraintError N'
 INSERT dbo.Rule_Evaluation(result_id,rule_id,standard_id,measured_value,passed)
 SELECT TOP(1) r.result_id,q.rule_id,r.standard_id,1,1
 FROM dbo.Compliance_Result r CROSS JOIN dbo.Compliance_Rule q
 WHERE r.standard_id<>q.standard_id ORDER BY r.result_id,q.rule_id;',547;
EXEC #ExpectConstraintError N'
 INSERT dbo.[Transaction](portfolio_id,stock_id,type,quantity,unit_price,transacted_at,holding_id)
 SELECT TOP(1) h.portfolio_id,s.stock_id,''BUY'',1,10,''20261208'',h.holding_id
 FROM dbo.Portfolio_Holding h CROSS JOIN dbo.Stock s WHERE h.stock_id<>s.stock_id
 ORDER BY h.holding_id,s.stock_id;',547;
EXEC #ExpectConstraintError N'
 INSERT dbo.Compliance_Result(stock_id,statement_id,standard_id,evaluated_at,automated_outcome,status,
 trigger_type,reason_summary,price_quote_id)
 SELECT TOP(1) r.stock_id,r.statement_id,r.standard_id,''20261208'',N''Compliant'',N''Compliant'',
 ''AUTO'',N''Invalid quote test'',p.price_quote_id FROM dbo.Compliance_Result r
 CROSS JOIN dbo.Price_Quote p WHERE r.stock_id<>p.stock_id ORDER BY r.result_id,p.price_quote_id;',547;
EXEC #ExpectConstraintError N'
 INSERT dbo.Company_Activity(company_id,activity_id,standard_id,revenue_share,classification,valid_from,version_no)
 VALUES(1,1,1,101,N''Permitted'',''20260101'',999);',547;
EXEC #ExpectConstraintError N'
 INSERT dbo.Portfolio_Holding(portfolio_id,stock_id,quantity,avg_purchase_price,closed_at)
 VALUES(1,40,-1,10,NULL);',547;
PRINT 'PASS: 9 direct constraint rejection cases.';
GO
DROP PROCEDURE #ExpectConstraintError;
