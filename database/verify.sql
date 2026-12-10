-- Read-only validation of the Phase 1 dataset. Run after schema, seed and queries.
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Counts TABLE (table_name sysname PRIMARY KEY, actual_rows int, minimum_rows int);
INSERT @Counts VALUES
('User', (SELECT COUNT(*) FROM dbo.[User]), 40),
('Portfolio', (SELECT COUNT(*) FROM dbo.Portfolio), 40),
('Portfolio_Holding', (SELECT COUNT(*) FROM dbo.Portfolio_Holding), 40),
('Transaction', (SELECT COUNT(*) FROM dbo.[Transaction]), 40),
('Alert', (SELECT COUNT(*) FROM dbo.Alert), 40),
('Report', (SELECT COUNT(*) FROM dbo.Report), 40),
('Price_Quote', (SELECT COUNT(*) FROM dbo.Price_Quote), 40),
('Stock', (SELECT COUNT(*) FROM dbo.Stock), 40),
('Compliance_Result', (SELECT COUNT(*) FROM dbo.Compliance_Result), 40),
('Financial_Statement', (SELECT COUNT(*) FROM dbo.Financial_Statement), 40),
('Rule_Evaluation', (SELECT COUNT(*) FROM dbo.Rule_Evaluation), 40),
('Ruling', (SELECT COUNT(*) FROM dbo.Ruling), 40),
('Financial_Metric', (SELECT COUNT(*) FROM dbo.Financial_Metric), 40),
('Company', (SELECT COUNT(*) FROM dbo.Company), 40),
('Company_Activity', (SELECT COUNT(*) FROM dbo.Company_Activity), 40),
('Compliance_Result_Activity', (SELECT COUNT(*) FROM dbo.Compliance_Result_Activity), 40),
('Sector', (SELECT COUNT(*) FROM dbo.Sector), 1),
('Business_Activity', (SELECT COUNT(*) FROM dbo.Business_Activity), 1),
('Compliance_Standard', (SELECT COUNT(*) FROM dbo.Compliance_Standard), 1),
('Compliance_Rule', (SELECT COUNT(*) FROM dbo.Compliance_Rule), 1),
('Metric_Definition', (SELECT COUNT(*) FROM dbo.Metric_Definition), 1);
SELECT * FROM @Counts ORDER BY table_name;
IF EXISTS (SELECT 1 FROM @Counts WHERE actual_rows < minimum_rows)
    THROW 51000, 'Missing table data or major table has fewer than 40 rows.', 1;

IF EXISTS (SELECT 1 FROM dbo.Portfolio p JOIN dbo.[User] u ON u.user_id=p.owner_user_id WHERE u.role <> 'Investor')
    THROW 51001, 'Portfolio owner must be Investor.', 1;
IF EXISTS (SELECT 1 FROM dbo.Report r LEFT JOIN dbo.Portfolio p ON p.portfolio_id=r.portfolio_id
    WHERE (CASE WHEN r.portfolio_id IS NULL THEN 0 ELSE 1 END
          + CASE WHEN r.stock_id IS NULL THEN 0 ELSE 1 END
          + CASE WHEN r.company_id IS NULL THEN 0 ELSE 1 END) <> 1
       OR (r.portfolio_id IS NOT NULL AND p.owner_user_id<>r.requester_user_id))
    THROW 51002, 'Invalid report scope or portfolio ownership.', 1;
IF EXISTS (SELECT 1 FROM dbo.Rule_Evaluation e
    JOIN dbo.Compliance_Result r ON r.result_id=e.result_id
    JOIN dbo.Compliance_Rule q ON q.rule_id=e.rule_id
    WHERE e.standard_id<>r.standard_id OR e.standard_id<>q.standard_id)
    THROW 51003, 'Rule and result standards disagree.', 1;
IF EXISTS (SELECT 1 FROM dbo.Compliance_Result r
    JOIN dbo.Stock s ON s.stock_id=r.stock_id
    JOIN dbo.Financial_Statement f ON f.statement_id=r.statement_id
    JOIN dbo.Price_Quote p ON p.price_quote_id=r.price_quote_id
    WHERE s.company_id<>f.company_id OR p.stock_id<>s.stock_id
       OR f.submitted_at>r.evaluated_at OR p.as_of_timestamp>r.evaluated_at)
    THROW 51004, 'Screening inputs disagree or occur after screening.', 1;
IF EXISTS (SELECT 1 FROM dbo.Compliance_Result_Activity x
    JOIN dbo.Compliance_Result r ON r.result_id=x.result_id
    JOIN dbo.Stock s ON s.stock_id=r.stock_id
    JOIN dbo.Company_Activity a ON a.company_activity_id=x.company_activity_id
    WHERE s.company_id<>a.company_id OR r.standard_id<>a.standard_id OR a.valid_from>r.evaluated_at)
    THROW 51005, 'Screening activity company, standard or date disagrees.', 1;
IF EXISTS (SELECT 1 FROM dbo.Financial_Statement f
    JOIN dbo.Financial_Statement old ON old.statement_id=f.corrected_from
    WHERE f.company_id<>old.company_id OR f.period_end<>old.period_end
       OR f.version_no<>old.version_no+1 OR old.archived_at IS NULL OR old.submitted_at>f.submitted_at)
    THROW 51006, 'Statement correction is not a consistent version.', 1;
IF EXISTS (SELECT company_id,period_end FROM dbo.Financial_Statement
    WHERE archived_at IS NULL GROUP BY company_id,period_end HAVING COUNT(*)>1)
    THROW 51007, 'Multiple current versions of one statement.', 1;
IF EXISTS (SELECT 1 FROM dbo.Ruling r JOIN dbo.[User] u ON u.user_id=r.analyst_user_id WHERE u.role<>'Sharia Analyst')
    THROW 51008, 'Ruling author must be Sharia Analyst.', 1;
IF EXISTS (SELECT 1 FROM dbo.Compliance_Rule r JOIN dbo.[User] u ON u.user_id=r.created_by_user_id WHERE u.role<>'Sharia Analyst')
    THROW 51009, 'Rule author must be Sharia Analyst.', 1;
IF EXISTS (SELECT 1 FROM dbo.Financial_Statement f JOIN dbo.[User] u ON u.user_id=f.submitted_by_user_id WHERE u.role<>'Sharia Analyst')
    THROW 51010, 'Statement author must be Sharia Analyst.', 1;
IF EXISTS (SELECT 1 FROM dbo.Alert a JOIN dbo.Portfolio p ON p.portfolio_id=a.portfolio_id
    JOIN dbo.Compliance_Result r ON r.result_id=a.result_id
    WHERE a.recipient_user_id<>p.owner_user_id OR NOT EXISTS
       (SELECT 1 FROM dbo.Portfolio_Holding h WHERE h.portfolio_id=p.portfolio_id AND h.stock_id=r.stock_id))
    THROW 51011, 'Alert recipient or portfolio holding disagrees.', 1;
IF (SELECT COUNT(DISTINCT state) FROM dbo.Alert)<>3
    THROW 51012, 'Seed must cover all three alert states.', 1;
IF (SELECT COUNT(DISTINCT status) FROM dbo.Compliance_Result)<>3
    THROW 51013, 'Seed must cover all three compliance states.', 1;
IF EXISTS (SELECT 1 FROM dbo.Portfolio_Holding h
    OUTER APPLY (SELECT SUM(CASE WHEN t.type='BUY' THEN t.quantity ELSE -t.quantity END) net_quantity
        FROM dbo.[Transaction] t WHERE t.holding_id=h.holding_id) a
    WHERE h.quantity<>COALESCE(a.net_quantity,0)
       OR (h.quantity=0 AND h.closed_at IS NULL) OR (h.quantity>0 AND h.closed_at IS NOT NULL))
    THROW 51014, 'Cached holding quantity or closure disagrees with transactions.', 1;
IF EXISTS (SELECT 1 FROM
    (SELECT SUM(CASE WHEN type='BUY' THEN quantity ELSE -quantity END)
        OVER (PARTITION BY holding_id ORDER BY transacted_at,transaction_id ROWS UNBOUNDED PRECEDING) balance
     FROM dbo.[Transaction]) history WHERE balance<0)
    THROW 51015, 'Transaction history oversells a holding.', 1;
IF EXISTS (SELECT 1 FROM dbo.[Transaction] t JOIN dbo.Portfolio_Holding h ON h.holding_id=t.holding_id
    JOIN dbo.Portfolio p ON p.portfolio_id=t.portfolio_id
    WHERE h.portfolio_id<>t.portfolio_id OR h.stock_id<>t.stock_id OR t.transacted_at<p.created_at)
    THROW 51016, 'Transaction holding or creation date disagrees.', 1;
IF EXISTS (SELECT company_id,standard_id,version_no FROM dbo.Company_Activity
    GROUP BY company_id,standard_id,version_no HAVING SUM(revenue_share)>100)
    THROW 51017, 'Activity shares exceed 100 percent.', 1;
IF EXISTS (SELECT 1 FROM dbo.Stock s CROSS APPLY
    (SELECT TOP (1) status FROM dbo.Compliance_Result r WHERE r.stock_id=s.stock_id ORDER BY evaluated_at DESC,result_id DESC) latest
    WHERE s.current_status<>latest.status)
    THROW 51018, 'Cached stock status disagrees with latest screening.', 1;

-- Replay weighted average cost in time order. A SELL preserves average cost;
-- closing the position resets it to zero before a later BUY reopens it.
DECLARE @Balances TABLE (holding_id int PRIMARY KEY, quantity decimal(19,4), average_cost decimal(19,4));
INSERT @Balances SELECT holding_id,0,0 FROM dbo.Portfolio_Holding;
DECLARE @HoldingId int, @Type varchar(4), @Quantity decimal(19,4), @Price decimal(19,4);
DECLARE cost_history CURSOR LOCAL FAST_FORWARD FOR
    SELECT holding_id,type,quantity,unit_price FROM dbo.[Transaction]
    ORDER BY transacted_at,transaction_id;
OPEN cost_history;
FETCH NEXT FROM cost_history INTO @HoldingId,@Type,@Quantity,@Price;
WHILE @@FETCH_STATUS=0
BEGIN
    UPDATE @Balances
    SET average_cost=CASE WHEN @Type='BUY'
            THEN (quantity*average_cost+@Quantity*@Price)/(quantity+@Quantity)
            WHEN quantity=@Quantity THEN 0 ELSE average_cost END,
        quantity=quantity+CASE WHEN @Type='BUY' THEN @Quantity ELSE -@Quantity END
    WHERE holding_id=@HoldingId;
    FETCH NEXT FROM cost_history INTO @HoldingId,@Type,@Quantity,@Price;
END;
CLOSE cost_history;
DEALLOCATE cost_history;
IF EXISTS (SELECT 1 FROM @Balances b JOIN dbo.Portfolio_Holding h ON h.holding_id=b.holding_id
    WHERE b.quantity<>h.quantity OR ABS(b.average_cost-h.avg_purchase_price)>0.0001)
    THROW 51021, 'Cached weighted average cost disagrees with transaction history.', 1;
IF EXISTS (SELECT 1 FROM dbo.Rule_Evaluation e JOIN dbo.Compliance_Rule r ON r.rule_id=e.rule_id
    WHERE e.passed<>CASE WHEN (r.operator='<=' AND e.measured_value<=r.threshold)
        OR (r.operator='>=' AND e.measured_value>=r.threshold)
        OR (r.operator='<' AND e.measured_value<r.threshold)
        OR (r.operator='>' AND e.measured_value>r.threshold)
        OR (r.operator='=' AND e.measured_value=r.threshold) THEN 1 ELSE 0 END)
    THROW 51022, 'Evaluation pass flag disagrees with its versioned rule.', 1;
IF EXISTS (SELECT 1 FROM dbo.Rule_Evaluation e
    JOIN dbo.Compliance_Result r ON r.result_id=e.result_id
    JOIN dbo.Compliance_Rule q ON q.rule_id=e.rule_id
    LEFT JOIN dbo.Financial_Metric m ON m.statement_id=r.statement_id AND m.metric_definition_id=q.metric_definition_id
    WHERE m.financial_metric_id IS NULL OR e.measured_value<>m.measured_value)
    THROW 51023, 'Evaluation measurement disagrees with its statement snapshot.', 1;
IF EXISTS (SELECT 1 FROM dbo.Compliance_Result r WHERE NOT EXISTS
    (SELECT 1 FROM dbo.Rule_Evaluation e WHERE e.result_id=r.result_id))
    THROW 51024, 'Every modeled screening result requires rule evaluations.', 1;
IF EXISTS (SELECT 1 FROM dbo.Compliance_Result r OUTER APPLY
    (SELECT TOP(1) decision FROM dbo.Ruling x WHERE x.result_id=r.result_id ORDER BY decided_at DESC,ruling_id DESC) ruling
    WHERE r.status<>COALESCE(ruling.decision,r.automated_outcome))
    THROW 51025, 'Effective result disagrees with latest ruling or automated outcome.', 1;
IF EXISTS (SELECT 1 FROM dbo.Ruling x JOIN dbo.Compliance_Result r ON r.result_id=x.result_id WHERE x.decided_at<r.evaluated_at)
    THROW 51026, 'Ruling predates its screening result.', 1;
IF EXISTS (SELECT 1 FROM dbo.Alert a JOIN dbo.Compliance_Result r ON r.result_id=a.result_id WHERE a.created_at<r.evaluated_at)
    THROW 51027, 'Alert predates its screening result.', 1;
IF EXISTS (SELECT x.result_id FROM dbo.Compliance_Result_Activity x
    JOIN dbo.Company_Activity a ON a.company_activity_id=x.company_activity_id
    GROUP BY x.result_id HAVING SUM(a.revenue_share)<>100 OR MIN(a.version_no)<>MAX(a.version_no))
    THROW 51028, 'Screening activity snapshot must use one complete 100 percent version.', 1;
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE is_disabled=1 OR is_not_trusted=1)
    THROW 51019, 'Foreign keys are disabled or untrusted.', 1;
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE is_disabled=1 OR is_not_trusted=1)
    THROW 51020, 'Check constraints are disabled or untrusted.', 1;

DBCC CHECKCONSTRAINTS WITH ALL_CONSTRAINTS;
DBCC CHECKDB WITH NO_INFOMSGS;
PRINT 'PASS: all tables populated; scopes, roles, versions, screening links, states, quantities and database integrity checked.';
