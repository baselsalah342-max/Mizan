SET QUOTED_IDENTIFIER ON;
-- Reproducible fictional data. Run once after schema.sql in an empty database.
-- Fixed demonstration date: 9 December 2026. Hash placeholders cannot authenticate.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF EXISTS (
    SELECT 1 FROM sys.partitions p JOIN sys.tables t ON t.object_id = p.object_id
    WHERE t.schema_id = SCHEMA_ID(N'dbo') AND p.index_id IN (0,1) AND p.rows > 0
)
    THROW 51000, N'Seed requires a freshly created empty schema.', 1;
BEGIN TRANSACTION;

DECLARE @i int = 1;
WHILE @i <= 40
BEGIN
    INSERT dbo.[User] (email,password_hash,role,account_status,full_name,risk_level,created_at)
    VALUES (CONCAT(N'investor',@i,N'@mizan.example'),N'!DEMO-NOT-A-VALID-PASSWORD-HASH!',N'Investor',N'Active',
        CONCAT(N'Sample Investor ',@i),CASE @i % 4 WHEN 0 THEN NULL WHEN 1 THEN N'Low' WHEN 2 THEN N'Medium' ELSE N'High' END,'2026-05-01');
    SET @i += 1;
END;
INSERT dbo.[User] (email,password_hash,role,account_status,full_name,risk_level,created_at) VALUES
(N'scholar1@mizan.example',N'!DEMO-NOT-A-VALID-PASSWORD-HASH!',N'Sharia Analyst',N'Active',N'Sample Scholar One',NULL,'2026-05-01'),
(N'scholar2@mizan.example',N'!DEMO-NOT-A-VALID-PASSWORD-HASH!',N'Sharia Analyst',N'Active',N'Sample Scholar Two',NULL,'2026-05-01'),
(N'admin@mizan.example',N'!DEMO-NOT-A-VALID-PASSWORD-HASH!',N'Admin',N'Active',N'Sample Administrator',NULL,'2026-05-01'),
(N'suspended@mizan.example',N'!DEMO-NOT-A-VALID-PASSWORD-HASH!',N'Investor',N'Suspended',N'Sample Suspended Investor',NULL,'2026-05-01');

INSERT dbo.Sector (name,active) VALUES
(N'Food and agriculture',1),(N'Transport and logistics',1),(N'Textiles and materials',1),
(N'Healthcare and technology',1),(N'Energy and services',1),(N'Former sample sector',0);
UPDATE dbo.Sector SET merged_into_sector_id=1 WHERE sector_id=6;

INSERT dbo.Business_Activity (name,description) VALUES
(N'Core production',N'Fictional manufacture and sale of ordinary goods.'),
(N'Ancillary services',N'Fictional services classified by the selected sample standard.'),
(N'Legacy operations',N'Fictional historical operations retained for screening snapshots.');
INSERT dbo.Compliance_Standard (name,version,active) VALUES
(N'Mizan Sample',N'2025',0),(N'Mizan Sample',N'2026',1);
INSERT dbo.Metric_Definition (name,unit) VALUES
(N'Total assets',N'EGP'),(N'Total debt',N'EGP'),(N'Cash and interest deposits',N'EGP'),
(N'Liquid assets',N'EGP'),(N'Total revenue',N'EGP'),(N'Non-compliant income',N'EGP'),
(N'Debt ratio',N'%'),(N'Deposit ratio',N'%'),(N'Income ratio',N'%'),(N'Liquidity ratio',N'%');
-- These are imaginary classroom standards, not an assertion about real Sharia policy.
-- The former version is deliberately lenient, preserving understandable pass/fail history.
INSERT dbo.Compliance_Rule (standard_id,metric_definition_id,threshold,operator,active,created_by_user_id,updated_at) VALUES
(1,7,100,'<=',1,41,'2026-05-01'),(1,8,100,'<=',1,41,'2026-05-01'),
(1,9,100,'<=',1,41,'2026-05-01'),(1,10,100,'<=',1,41,'2026-05-01'),
(2,7,33,'<=',1,42,'2026-11-01'),(2,8,33,'<=',1,42,'2026-11-01'),
(2,9,5,'<=',1,42,'2026-11-01'),(2,10,70,'<=',1,42,'2026-11-01');

SET @i=1;
WHILE @i <= 40
BEGIN
    INSERT dbo.Company (sector_id,name,active)
    VALUES (1+(@i-1)%5,CASE @i WHEN 1 THEN N'Nile Delta Foods' WHEN 2 THEN N'Cairo Logistics'
        WHEN 3 THEN N'Luxor Textiles' ELSE CONCAT(N'Mizan Sample Company ',@i) END,1);
    INSERT dbo.Stock (company_id,ticker,current_status)
    VALUES (@i,CASE @i WHEN 1 THEN N'NDFD' WHEN 2 THEN N'CLOG' WHEN 3 THEN N'LXTL' ELSE CONCAT(N'MZN',RIGHT(CONCAT(N'000',@i),3)) END,
        CASE @i%3 WHEN 1 THEN N'Compliant' WHEN 2 THEN N'Non-compliant' ELSE N'Under review' END);
    INSERT dbo.Portfolio (owner_user_id,name,created_at) VALUES (@i,CONCAT(N'Sample Portfolio ',@i),'2026-06-01');
    INSERT dbo.Portfolio_Holding (portfolio_id,stock_id,quantity,avg_purchase_price,closed_at) VALUES (@i,@i,15,11,NULL);
    INSERT dbo.Price_Quote (stock_id,price,as_of_timestamp,source) VALUES (@i,20+@i,'2026-07-31T12:00:00',N'Fictional classroom quote');
    INSERT dbo.Financial_Statement (company_id,version_no,period_end,corrected_from,submitted_by_user_id,submitted_at,archived_at)
    VALUES (@i,1,'2026-06-30',NULL,41,'2026-07-05',CASE WHEN @i<=5 THEN CAST('2026-12-02' AS datetime2(0)) END);
    SET @i+=1;
END;
INSERT dbo.Portfolio (owner_user_id,name,created_at) VALUES (1,N'Empty demonstration portfolio','2026-06-01');
INSERT dbo.Portfolio_Holding (portfolio_id,stock_id,quantity,avg_purchase_price,closed_at) VALUES
(1,2,15,11,NULL),(1,3,15,11,NULL),(1,4,0,0,'2026-09-10T12:00:00');

-- Correct only the first five companies. The original rows remain immutable snapshots.
SET @i=1;
WHILE @i<=5
BEGIN
    INSERT dbo.Financial_Statement (company_id,version_no,period_end,corrected_from,submitted_by_user_id,submitted_at)
    VALUES (@i,2,'2026-06-30',@i,42,'2026-12-02');
    SET @i+=1;
END;
DECLARE @statement int=1, @company int, @revenue decimal(19,4), @debt decimal(19,4), @income decimal(19,4);
WHILE @statement<=45
BEGIN
    SET @company=CASE WHEN @statement<=40 THEN @statement ELSE @statement-40 END;
    SET @revenue=500+@company+CASE WHEN @statement>40 THEN 10 ELSE 0 END;
    SET @debt=CASE WHEN @company%3=2 THEN 45 ELSE 18 END;
    SET @income=CASE WHEN @company%3=2 THEN 8 ELSE 2 END;
    INSERT dbo.Financial_Metric (statement_id,metric_definition_id,measured_value) VALUES
    (@statement,1,1000),(@statement,2,@debt*10),(@statement,3,200),(@statement,4,500),
    (@statement,5,@revenue),(@statement,6,@revenue*@income/100),
    (@statement,7,@debt),(@statement,8,20),(@statement,9,@income),(@statement,10,50);
    SET @statement+=1;
END;

-- All purchases predate December's downgrade; existing non-compliant holdings may be sold.
-- Equal buy quantities at 10 and 12 produce average cost 11. A sell preserves that average.
SET @i=1;
WHILE @i<=43
BEGIN
    DECLARE @portfolio int, @stock int;
    SELECT @portfolio=portfolio_id,@stock=stock_id FROM dbo.Portfolio_Holding WHERE holding_id=@i;
    INSERT dbo.[Transaction] (portfolio_id,stock_id,type,quantity,unit_price,transacted_at,holding_id) VALUES
    (@portfolio,@stock,'BUY',10,10,'2026-09-01T12:00:00',@i),
    (@portfolio,@stock,'BUY',10,12,'2026-09-05T12:00:00',@i),
    (@portfolio,@stock,'SELL',CASE WHEN @i=43 THEN 20 ELSE 5 END,15,'2026-09-10T12:00:00',@i);
    SET @i+=1;
END;
-- Latest quote IDs are 41..80; original quote IDs 1..40 belong to the August results.
INSERT dbo.Price_Quote (stock_id,price,as_of_timestamp,source)
SELECT stock_id,22+stock_id,'2026-12-04T12:00:00',N'Fictional classroom quote' FROM dbo.Stock ORDER BY stock_id;

-- A snapshot version covers the whole company/standard activity mix, totaling 100%.
SET @i=1;
WHILE @i<=40
BEGIN
    INSERT dbo.Company_Activity (company_id,activity_id,standard_id,revenue_share,classification,valid_from,version_no)
    VALUES (@i,3,1,100,N'Permitted','2026-07-01',1);
    SET @i+=1;
END;
SET @i=1;
WHILE @i<=40
BEGIN
    INSERT dbo.Company_Activity (company_id,activity_id,standard_id,revenue_share,classification,valid_from,version_no) VALUES
    (@i,1,2,80,N'Permitted','2026-12-03',1),
    (@i,2,2,20,CASE @i%3 WHEN 1 THEN N'Permitted' WHEN 2 THEN N'Prohibited' ELSE N'Doubtful' END,'2026-12-03',1);
    SET @i+=1;
END;

SET @i=1;
WHILE @i<=40
BEGIN
    INSERT dbo.Compliance_Result (stock_id,statement_id,standard_id,evaluated_at,automated_outcome,status,trigger_type,triggered_by_user_id,reason_summary,price_quote_id)
    VALUES (@i,@i,1,'2026-08-01T12:00:00',N'Compliant',CASE WHEN @i%3=1 THEN N'Under review' ELSE N'Compliant' END,
        'AUTO',NULL,N'Fictional historical screening under the former sample standard.',@i);
    INSERT dbo.Rule_Evaluation (result_id,rule_id,measured_value,passed,standard_id)
    SELECT @i,r.rule_id,m.measured_value,1,1
    FROM dbo.Compliance_Rule r JOIN dbo.Financial_Metric m ON m.metric_definition_id=r.metric_definition_id
    WHERE r.standard_id=1 AND m.statement_id=@i;
    INSERT dbo.Compliance_Result_Activity (result_id,company_activity_id) VALUES (@i,@i);
    INSERT dbo.Ruling (result_id,analyst_user_id,decision,justification,decided_at)
    VALUES (@i,41,CASE WHEN @i%3=1 THEN N'Under review' ELSE N'Compliant' END,
        CASE WHEN @i%3=1 THEN N'Fictional scholar retained review pending the next statement and standard version.'
        ELSE N'Fictional scholar confirmed the historical sample measurements and activity snapshot.' END,'2026-08-02T12:00:00');
    SET @i+=1;
END;
SET @i=1;
WHILE @i<=40
BEGIN
    SET @statement=CASE WHEN @i<=5 THEN @i+40 ELSE @i END;
    DECLARE @status nvarchar(20)=CASE @i%3 WHEN 1 THEN N'Compliant' WHEN 2 THEN N'Non-compliant' ELSE N'Under review' END;
    INSERT dbo.Compliance_Result (stock_id,statement_id,standard_id,evaluated_at,automated_outcome,status,trigger_type,triggered_by_user_id,reason_summary,price_quote_id)
    VALUES (@i,@statement,2,'2026-12-05T12:00:00',@status,@status,
        CASE WHEN @i%2=0 THEN 'MANUAL' ELSE 'AUTO' END,CASE WHEN @i%2=0 THEN 42 END,
        CASE @i%3 WHEN 1 THEN N'Fictional ratios and activities pass the current sample standard.'
        WHEN 2 THEN N'Fictional debt and income ratios fail; the activity snapshot includes prohibited revenue.'
        ELSE N'Fictional ratios pass, but a doubtful activity requires a scholar review.' END,@i+40);
    INSERT dbo.Rule_Evaluation (result_id,rule_id,measured_value,passed,standard_id)
    SELECT @i+40,r.rule_id,m.measured_value,CASE WHEN m.measured_value<=r.threshold THEN 1 ELSE 0 END,2
    FROM dbo.Compliance_Rule r JOIN dbo.Financial_Metric m ON m.metric_definition_id=r.metric_definition_id
    WHERE r.standard_id=2 AND m.statement_id=@statement;
    INSERT dbo.Compliance_Result_Activity (result_id,company_activity_id)
    SELECT @i+40,company_activity_id FROM dbo.Company_Activity WHERE company_id=@i AND standard_id=2;
    IF @i%3<>0
        INSERT dbo.Ruling (result_id,analyst_user_id,decision,justification,decided_at)
        VALUES (@i+40,42,@status,N'Fictional scholar confirmed the supplied ratios and the exact current activity snapshot.','2026-12-05T12:30:00');
    INSERT dbo.Alert (recipient_user_id,result_id,state,created_at,previous_status,new_status,handled_at,dismissed_at,archived_at,portfolio_id)
    VALUES (@i,@i+40,CASE @i%3 WHEN 1 THEN 'open' WHEN 2 THEN 'handled' ELSE 'dismissed' END,'2026-12-05T13:00:00',
        CASE WHEN @i%3=1 THEN N'Under review' ELSE N'Compliant' END,@status,
        CASE WHEN @i%3=2 THEN CAST('2026-12-06T12:00:00' AS datetime2(0)) END,
        CASE WHEN @i%3=0 THEN CAST('2026-12-06T12:00:00' AS datetime2(0)) END,NULL,@i);
    INSERT dbo.Report (requester_user_id,report_type,filter_parameters,generated_at,portfolio_id,stock_id,company_id)
    VALUES (@i,CASE WHEN @i%3=2 THEN N'Stock detail' ELSE N'Compliance summary' END,N'Summary only','2026-12-07',
        CASE WHEN @i%3=1 THEN @i END,CASE WHEN @i%3=2 THEN @i END,CASE WHEN @i%3=0 THEN @i END);
    SET @i+=1;
END;
INSERT dbo.Alert (recipient_user_id,result_id,state,created_at,previous_status,new_status,handled_at,dismissed_at,archived_at,portfolio_id) VALUES
(1,42,'open','2026-12-05T13:00:00',N'Compliant',N'Non-compliant',NULL,NULL,NULL,1),
(1,43,'open','2026-12-05T13:00:00',N'Compliant',N'Under review',NULL,NULL,NULL,1);

COMMIT TRANSACTION;
PRINT N'Fictional Mizan seed complete. No real sign-in, screening or report generation occurred.';
