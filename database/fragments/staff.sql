-- DB-02B: staff SQL. Actor IDs are explicit demo inputs, not authentication.
-- All sample EXEC calls are comments. No sample writes run during installation.
GO
CREATE OR ALTER PROCEDURE dbo.StaffRequireRole
    @ActorId int, @RequiredRole nvarchar(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.[User] WHERE user_id = @ActorId AND account_status = N'Active'
        AND role IN (N'Sharia Analyst', N'Admin') AND (@RequiredRole IS NULL OR role = @RequiredRole))
        THROW 51000, 'An active staff member with the required role is needed.', 1;
END;
GO
CREATE OR ALTER PROCEDURE dbo.StaffReviewQueue
    @ActorId int, @Search nvarchar(150) = N'', @FailedOnly bit = 0, @WaitingOnly bit = 1, @IncludeSummary bit = 1, @FailedMetricId int = NULL, @WaitingBand varchar(7) = NULL, @IncludeFailureColumns bit = 0
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId;
    SELECT r.result_id, s.ticker, c.name AS company, r.automated_outcome, r.status, r.evaluated_at,
        st.name AS standard_name, st.version, e.failed_rules, DATEDIFF(day, r.evaluated_at, SYSUTCDATETIME()) AS waiting_days,
        failure.metric AS failed_metric, failure.measured_value AS failed_measured, failure.threshold AS failed_threshold,
        failure.operator AS failed_operator, failure.unit AS failed_unit
    INTO #ReviewQueue
    FROM dbo.Stock s JOIN dbo.Company c ON c.company_id = s.company_id
    CROSS APPLY (SELECT TOP (1) * FROM dbo.Compliance_Result x WHERE x.stock_id = s.stock_id ORDER BY evaluated_at DESC, result_id DESC) r
    JOIN dbo.Compliance_Standard st ON st.standard_id = r.standard_id
    CROSS APPLY (SELECT COUNT(*) AS failed_rules FROM dbo.Rule_Evaluation x WHERE x.result_id = r.result_id AND x.passed = 0) e
    OUTER APPLY (SELECT TOP (1) m.name AS metric, x.measured_value, k.threshold, k.operator, m.unit
        FROM dbo.Rule_Evaluation x JOIN dbo.Compliance_Rule k ON k.rule_id=x.rule_id
        JOIN dbo.Metric_Definition m ON m.metric_definition_id=k.metric_definition_id
        WHERE x.result_id=r.result_id AND x.passed=0 AND (@FailedMetricId IS NULL OR m.metric_definition_id=@FailedMetricId)
        ORDER BY x.evaluation_id) failure
    OUTER APPLY (SELECT TOP (1) decision FROM dbo.Ruling x WHERE x.result_id = r.result_id ORDER BY decided_at DESC, ruling_id DESC) latest_ruling
    WHERE (s.ticker LIKE N'%' + @Search + N'%' OR c.name LIKE N'%' + @Search + N'%')
        AND (r.status <> N'Compliant' OR e.failed_rules > 0)
        AND (@FailedOnly = 0 OR e.failed_rules > 0)
        AND (@FailedMetricId IS NULL OR failure.metric IS NOT NULL)
        AND (@WaitingBand IS NULL
             OR (@WaitingBand='week' AND DATEDIFF(day,r.evaluated_at,SYSUTCDATETIME()) <= 7)
             OR (@WaitingBand='older' AND DATEDIFF(day,r.evaluated_at,SYSUTCDATETIME()) > 7))
        AND (@WaitingOnly = 0 OR latest_ruling.decision IS NULL OR latest_ruling.decision = N'Under review')
    ;
    IF @IncludeFailureColumns = 1
        SELECT * FROM #ReviewQueue ORDER BY evaluated_at, result_id;
    ELSE
        SELECT result_id, ticker, company, automated_outcome, status, evaluated_at, standard_name, version, failed_rules, waiting_days
        FROM #ReviewQueue ORDER BY evaluated_at, result_id;
    IF @IncludeSummary = 1 SELECT COUNT(*) AS rulings_this_week FROM dbo.Ruling WHERE decided_at >= DATEADD(day, -7, SYSUTCDATETIME());
END;
GO
CREATE OR ALTER PROCEDURE dbo.StaffResult @ActorId int, @ResultId int
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId;
    IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE result_id = @ResultId) THROW 51001, 'Unknown screening result.', 1;
    SELECT r.*, s.ticker, c.name AS company, st.name AS standard_name, st.version AS standard_version,
        fs.period_end, fs.version_no AS statement_version, q.price, q.as_of_timestamp
    FROM dbo.Compliance_Result r JOIN dbo.Stock s ON s.stock_id = r.stock_id JOIN dbo.Company c ON c.company_id = s.company_id
    JOIN dbo.Compliance_Standard st ON st.standard_id = r.standard_id JOIN dbo.Financial_Statement fs ON fs.statement_id = r.statement_id
    JOIN dbo.Price_Quote q ON q.price_quote_id = r.price_quote_id WHERE r.result_id = @ResultId;
    SELECT e.*, m.name AS metric, m.unit, cr.operator, cr.threshold FROM dbo.Rule_Evaluation e
    JOIN dbo.Compliance_Rule cr ON cr.rule_id = e.rule_id JOIN dbo.Metric_Definition m ON m.metric_definition_id = cr.metric_definition_id
    WHERE e.result_id = @ResultId ORDER BY e.evaluation_id;
    SELECT a.*, b.name, b.description FROM dbo.Compliance_Result_Activity link
    JOIN dbo.Company_Activity a ON a.company_activity_id = link.company_activity_id JOIN dbo.Business_Activity b ON b.activity_id = a.activity_id
    WHERE link.result_id = @ResultId ORDER BY a.company_activity_id;
    SELECT r.*, u.full_name AS analyst FROM dbo.Ruling r JOIN dbo.[User] u ON u.user_id = r.analyst_user_id
    WHERE r.result_id = @ResultId ORDER BY r.decided_at DESC, r.ruling_id DESC;
END;
GO
CREATE OR ALTER PROCEDURE dbo.ScholarRuling
    @ActorId int, @ResultId int, @Action nvarchar(10), @Justification nvarchar(max), @RulingId int = NULL OUTPUT, @ExpectedRulingId int = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Sharia Analyst';
    SET @Justification = TRIM(@Justification);
    IF @Action IS NULL OR @Action NOT IN (N'confirm', N'override', N'review') THROW 51002, 'Choose confirm, override or review.', 1;
    IF @Justification IS NULL OR LEN(@Justification) < 20 OR LEN(@Justification) > 2000 THROW 51003, 'Justification needs 20 to 2000 non-padding characters.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @StockId int, @Outcome nvarchar(20), @Previous nvarchar(20), @Decision nvarchar(20), @Now datetime2(0) = SYSUTCDATETIME();
        SELECT @StockId = stock_id FROM dbo.Compliance_Result WHERE result_id = @ResultId;
        IF @StockId IS NULL THROW 51001, 'Unknown screening result.', 1;
        SELECT @Previous = current_status FROM dbo.Stock WITH (UPDLOCK, HOLDLOCK) WHERE stock_id = @StockId;
        SELECT @Outcome = automated_outcome FROM dbo.Compliance_Result WITH (UPDLOCK, HOLDLOCK) WHERE result_id = @ResultId;
        IF @ExpectedRulingId IS NOT NULL AND @ExpectedRulingId <> ISNULL(
            (SELECT TOP (1) ruling_id FROM dbo.Ruling WHERE result_id=@ResultId ORDER BY decided_at DESC, ruling_id DESC), 0)
            THROW 51040, 'The ruling changed after this page opened. Reload the result before issuing another decision.', 1;
        SET @Decision = CASE @Action WHEN N'confirm' THEN @Outcome WHEN N'override' THEN N'Compliant' ELSE N'Under review' END;
        INSERT dbo.Ruling(result_id, analyst_user_id, decision, justification, decided_at) VALUES (@ResultId, @ActorId, @Decision, @Justification, @Now);
        SET @RulingId = CONVERT(int, SCOPE_IDENTITY());
        UPDATE dbo.Compliance_Result SET status = @Decision WHERE result_id = @ResultId;
        IF @ResultId = (SELECT TOP (1) result_id FROM dbo.Compliance_Result WHERE stock_id = @StockId ORDER BY evaluated_at DESC, result_id DESC)
        BEGIN
            UPDATE dbo.Stock SET current_status = @Decision WHERE stock_id = @StockId;
            IF @Previous <> @Decision
                INSERT dbo.Alert(recipient_user_id, result_id, state, created_at, previous_status, new_status, portfolio_id)
                SELECT p.owner_user_id, @ResultId, 'open', @Now, @Previous, @Decision, p.portfolio_id
                FROM dbo.Portfolio_Holding h JOIN dbo.Portfolio p ON p.portfolio_id = h.portfolio_id WHERE h.stock_id = @StockId AND h.quantity > 0;
        END;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
-- Internal evaluator. The caller supplies the transaction and verifies the Analyst role.
CREATE OR ALTER PROCEDURE dbo.EvaluateStockListing
    @ActorId int, @StockId int, @StatementId int, @StandardId int, @PriceQuoteId int,
    @Automatic bit, @ResultId int OUTPUT, @BlockCode int OUTPUT, @BlockReason nvarchar(160) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @ResultId = NULL;
    SET @BlockCode = NULL;
    SET @BlockReason = NULL;

    DECLARE @CompanyId int, @Previous nvarchar(20), @Outcome nvarchar(20), @Now datetime2(0) = SYSUTCDATETIME();
    SELECT @CompanyId = company_id FROM dbo.Stock WHERE stock_id=@StockId;

    -- Match statement saves: lock the company before the stock and statement.
    IF NOT EXISTS (SELECT 1 FROM dbo.Company WITH (UPDLOCK, HOLDLOCK) WHERE company_id=@CompanyId AND active=1)
    BEGIN
        SET @BlockCode = 51004;
        SET @BlockReason = N'Choose a stock belonging to an active company.';
        RETURN;
    END;
    SELECT @Previous = current_status FROM dbo.Stock WITH (UPDLOCK, HOLDLOCK) WHERE stock_id=@StockId;
    IF NOT EXISTS (SELECT 1 FROM dbo.Financial_Statement WITH (HOLDLOCK) WHERE statement_id=@StatementId AND company_id=@CompanyId AND archived_at IS NULL AND submitted_at<=@Now)
    BEGIN
        SET @BlockCode = 51005;
        SET @BlockReason = N'Statement must be a current snapshot of this company.';
        RETURN;
    END;
    IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Standard WITH (HOLDLOCK) WHERE standard_id=@StandardId AND active=1)
    BEGIN
        SET @BlockCode = 51006;
        SET @BlockReason = N'Choose an active standard.';
        RETURN;
    END;
    IF @PriceQuoteId IS NULL
        SELECT TOP (1) @PriceQuoteId = price_quote_id FROM dbo.Price_Quote
        WHERE stock_id=@StockId AND as_of_timestamp<=@Now ORDER BY as_of_timestamp DESC,price_quote_id DESC;
    IF NOT EXISTS (SELECT 1 FROM dbo.Price_Quote WHERE price_quote_id=@PriceQuoteId AND stock_id=@StockId AND as_of_timestamp<=@Now)
    BEGIN
        SET @BlockCode = 51007;
        SET @BlockReason = N'Quote must belong to this stock and cannot be in the future.';
        RETURN;
    END;
    IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Rule WITH (HOLDLOCK) WHERE standard_id=@StandardId AND active=1)
    BEGIN
        SET @BlockCode = 51008;
        SET @BlockReason = N'Standard needs active rules.';
        RETURN;
    END;
    IF EXISTS (SELECT 1 FROM dbo.Compliance_Rule cr LEFT JOIN dbo.Financial_Metric fm ON fm.metric_definition_id=cr.metric_definition_id AND fm.statement_id=@StatementId
        WHERE cr.standard_id=@StandardId AND cr.active=1 AND fm.financial_metric_id IS NULL)
    BEGIN
        SET @BlockCode = 51009;
        SET @BlockReason = N'Statement is missing a required supplied screening metric.';
        RETURN;
    END;

    DECLARE @Evaluations TABLE (rule_id int, measured_value decimal(19,4), passed bit);
    INSERT @Evaluations
    SELECT cr.rule_id, fm.measured_value, CASE WHEN
        (cr.operator = '<=' AND fm.measured_value <= cr.threshold) OR (cr.operator = '>=' AND fm.measured_value >= cr.threshold) OR
        (cr.operator = '<' AND fm.measured_value < cr.threshold) OR (cr.operator = '>' AND fm.measured_value > cr.threshold) OR
        (cr.operator = '=' AND fm.measured_value = cr.threshold) THEN 1 ELSE 0 END
    FROM dbo.Compliance_Rule cr WITH (HOLDLOCK) JOIN dbo.Financial_Metric fm ON fm.metric_definition_id=cr.metric_definition_id AND fm.statement_id=@StatementId
    WHERE cr.standard_id=@StandardId AND cr.active=1;

    DECLARE @Activities TABLE (company_activity_id int, classification nvarchar(12), revenue_share decimal(9,4));
    INSERT @Activities
    SELECT company_activity_id, classification, revenue_share FROM dbo.Company_Activity WITH (HOLDLOCK)
    WHERE company_id=@CompanyId AND standard_id=@StandardId AND valid_from<=CONVERT(date,@Now)
        AND version_no=(SELECT MAX(version_no) FROM dbo.Company_Activity
            WHERE company_id=@CompanyId AND standard_id=@StandardId AND valid_from<=CONVERT(date,@Now));
    IF NOT EXISTS (SELECT 1 FROM @Activities) OR (SELECT SUM(revenue_share) FROM @Activities) <> 100
    BEGIN
        SET @BlockCode = 51010;
        SET @BlockReason = N'Current activity snapshot must total 100 percent.';
        RETURN;
    END;

    SET @Outcome = CASE WHEN EXISTS (SELECT 1 FROM @Evaluations WHERE passed=0)
            OR EXISTS (SELECT 1 FROM @Activities WHERE classification=N'Prohibited' AND revenue_share>0) THEN N'Non-compliant'
        WHEN EXISTS (SELECT 1 FROM @Activities WHERE classification=N'Doubtful' AND revenue_share>0) THEN N'Under review'
        ELSE N'Compliant' END;
    INSERT dbo.Compliance_Result(stock_id,statement_id,standard_id,evaluated_at,automated_outcome,status,
        trigger_type,triggered_by_user_id,reason_summary,price_quote_id)
    VALUES (@StockId,@StatementId,@StandardId,@Now,@Outcome,@Outcome,CASE WHEN @Automatic=1 THEN 'AUTO' ELSE 'MANUAL' END,
        CASE WHEN @Automatic=0 THEN @ActorId END,
        N'Recorded statement metrics evaluated against active rules and the current activity snapshot.',@PriceQuoteId);
    SET @ResultId = CONVERT(int,SCOPE_IDENTITY());
    INSERT dbo.Rule_Evaluation(result_id,rule_id,measured_value,passed,standard_id)
    SELECT @ResultId,rule_id,measured_value,passed,@StandardId FROM @Evaluations;
    INSERT dbo.Compliance_Result_Activity(result_id,company_activity_id)
    SELECT @ResultId,company_activity_id FROM @Activities;
    UPDATE dbo.Stock SET current_status=@Outcome WHERE stock_id=@StockId;

    IF @Previous <> @Outcome
        INSERT dbo.Alert(recipient_user_id,result_id,state,created_at,previous_status,new_status,portfolio_id)
        SELECT p.owner_user_id,@ResultId,'open',@Now,@Previous,@Outcome,p.portfolio_id
        FROM dbo.Portfolio_Holding h JOIN dbo.Portfolio p ON p.portfolio_id=h.portfolio_id
        WHERE h.stock_id=@StockId AND h.quantity>0;
END;
GO
CREATE OR ALTER PROCEDURE dbo.ScholarManualScreen
    @ActorId int, @StockId int, @StatementId int, @StandardId int,
    @PriceQuoteId int = NULL, @ResultId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Sharia Analyst';
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @BlockCode int, @BlockReason nvarchar(160);
        EXEC dbo.EvaluateStockListing @ActorId,@StockId,@StatementId,@StandardId,@PriceQuoteId,0,
            @ResultId OUTPUT,@BlockCode OUTPUT,@BlockReason OUTPUT;
        IF @BlockCode IS NOT NULL THROW @BlockCode,@BlockReason,1;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.StaffStatements @ActorId int, @CompanyId int = NULL, @StatementId int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId;
    SELECT fs.*, c.name AS company, u.full_name AS submitted_by FROM dbo.Financial_Statement fs
    JOIN dbo.Company c ON c.company_id = fs.company_id JOIN dbo.[User] u ON u.user_id = fs.submitted_by_user_id
    WHERE (@CompanyId IS NULL OR fs.company_id = @CompanyId) AND (@StatementId IS NULL OR fs.statement_id = @StatementId)
    ORDER BY fs.company_id, fs.period_end DESC, fs.version_no DESC;
    SELECT fm.*, md.name, md.unit FROM dbo.Financial_Metric fm JOIN dbo.Metric_Definition md ON md.metric_definition_id = fm.metric_definition_id
    JOIN dbo.Financial_Statement fs ON fs.statement_id = fm.statement_id
    WHERE (@CompanyId IS NULL OR fs.company_id = @CompanyId) AND (@StatementId IS NULL OR fs.statement_id = @StatementId)
    ORDER BY fm.statement_id, fm.metric_definition_id;
END;
GO
CREATE OR ALTER PROCEDURE dbo.ScholarAddStatement
    @ActorId int, @CompanyId int, @PeriodEnd date,
    @TotalAssets decimal(19,4), @TotalDebt decimal(19,4), @CashDeposits decimal(19,4), @LiquidAssets decimal(19,4),
    @TotalRevenue decimal(19,4), @NonCompliantIncome decimal(19,4), @CorrectedFrom int = NULL,
    @DebtRatio decimal(19,4) = NULL, @DepositRatio decimal(19,4) = NULL, @IncomeRatio decimal(19,4) = NULL, @LiquidityRatio decimal(19,4) = NULL,
    @StatementId int = NULL OUTPUT, @ScreenedCount int = NULL OUTPUT,
    @SkippedCount int = NULL OUTPUT, @ScreeningNote nvarchar(400) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Sharia Analyst';
    IF @PeriodEnd IS NULL OR @PeriodEnd < '20000101' OR @PeriodEnd > CONVERT(date, SYSUTCDATETIME()) THROW 51011, 'Period end must be between 2000 and today.', 1;
    IF @TotalAssets IS NULL OR @TotalDebt IS NULL OR @CashDeposits IS NULL OR @LiquidAssets IS NULL OR @TotalRevenue IS NULL OR @NonCompliantIncome IS NULL
        OR @TotalAssets < 0 OR @TotalDebt < 0 OR @CashDeposits < 0 OR @LiquidAssets < 0 OR @TotalRevenue < 0 OR @NonCompliantIncome < 0
        OR @CashDeposits > @TotalAssets OR @LiquidAssets > @TotalAssets OR @NonCompliantIncome > @TotalRevenue THROW 51012, 'Invalid financial figures or cross-field relationship.', 1;
    IF @DebtRatio < 0 OR @DebtRatio > 100 OR @DepositRatio < 0 OR @DepositRatio > 100 OR @IncomeRatio < 0 OR @IncomeRatio > 100 OR @LiquidityRatio < 0 OR @LiquidityRatio > 100
        THROW 51013, 'Supplied illustrative ratios must be between zero and 100.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @Version int = 1, @Now datetime2(0) = SYSUTCDATETIME(), @Current int;
        IF NOT EXISTS (SELECT 1 FROM dbo.Company WITH (UPDLOCK, HOLDLOCK) WHERE company_id = @CompanyId AND active = 1) THROW 51014, 'Choose an active company.', 1;
        SELECT TOP (1) @Current = statement_id, @Version = version_no + 1 FROM dbo.Financial_Statement WITH (UPDLOCK, HOLDLOCK)
        WHERE company_id = @CompanyId AND period_end = @PeriodEnd ORDER BY version_no DESC;
        IF (@Current IS NULL AND @CorrectedFrom IS NOT NULL) OR (@Current IS NOT NULL AND (@CorrectedFrom IS NULL OR @CorrectedFrom <> @Current))
            THROW 51015, 'Correction must reference the latest statement of the same company and period.', 1;
        IF @Current IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.Financial_Statement WHERE statement_id = @Current AND archived_at IS NOT NULL)
            THROW 51015, 'The correction target is already archived.', 1;
        DECLARE @Metrics TABLE (name nvarchar(140), value decimal(19,4));
        INSERT @Metrics VALUES (N'Total assets', @TotalAssets), (N'Total debt', @TotalDebt), (N'Cash and interest deposits', @CashDeposits),
            (N'Liquid assets', @LiquidAssets), (N'Total revenue', @TotalRevenue), (N'Non-compliant income', @NonCompliantIncome);
        -- Ratios are explicitly supplied fictional measurements, not guessed from a quote.
        IF @DebtRatio IS NOT NULL INSERT @Metrics VALUES (N'Debt ratio', @DebtRatio);
        IF @DepositRatio IS NOT NULL INSERT @Metrics VALUES (N'Deposit ratio', @DepositRatio);
        IF @IncomeRatio IS NOT NULL INSERT @Metrics VALUES (N'Income ratio', @IncomeRatio);
        IF @LiquidityRatio IS NOT NULL INSERT @Metrics VALUES (N'Liquidity ratio', @LiquidityRatio);
        IF EXISTS (SELECT 1 FROM @Metrics x LEFT JOIN dbo.Metric_Definition md ON md.name = x.name WHERE md.metric_definition_id IS NULL) THROW 51016, 'Required metric definitions are missing.', 1;
        INSERT dbo.Financial_Statement(company_id, version_no, period_end, corrected_from, submitted_by_user_id, submitted_at)
        VALUES (@CompanyId, @Version, @PeriodEnd, @CorrectedFrom, @ActorId, @Now);
        SET @StatementId = CONVERT(int, SCOPE_IDENTITY());
        INSERT dbo.Financial_Metric(statement_id, metric_definition_id, measured_value)
        SELECT @StatementId, md.metric_definition_id, x.value FROM @Metrics x JOIN dbo.Metric_Definition md ON md.name = x.name;
        IF @Current IS NOT NULL UPDATE dbo.Financial_Statement SET archived_at = @Now WHERE statement_id = @Current;
        SET @ScreenedCount = 0;
        SELECT @SkippedCount = COUNT(*) FROM dbo.Stock WHERE company_id=@CompanyId;
        SET @ScreeningNote = NULL;

        -- Historical corrections must not supersede a more recent financial period.
        IF EXISTS (SELECT 1 FROM dbo.Financial_Statement
                   WHERE company_id=@CompanyId AND period_end>@PeriodEnd AND archived_at IS NULL)
            SET @ScreeningNote = N'Historical period saved. Current screening uses the most recent financial period.';
        ELSE
        BEGIN
            DECLARE @StockId int, @Ticker nvarchar(16), @StandardId int, @ResultId int,
                    @BlockCode int, @BlockReason nvarchar(160);
            DECLARE listings CURSOR LOCAL FAST_FORWARD FOR
            SELECT s.stock_id,s.ticker,applicable.standard_id
            FROM dbo.Stock s
            OUTER APPLY (SELECT TOP (1) r.standard_id FROM dbo.Compliance_Result r WHERE r.stock_id=s.stock_id
                         ORDER BY r.evaluated_at DESC,r.result_id DESC) prior
            OUTER APPLY (SELECT TOP (1) st.standard_id FROM dbo.Compliance_Standard st
                         WHERE st.active=1
                           AND EXISTS (SELECT 1 FROM dbo.Compliance_Rule k WHERE k.standard_id=st.standard_id AND k.active=1)
                           AND EXISTS (SELECT 1 FROM dbo.Company_Activity a WHERE a.company_id=@CompanyId
                                       AND a.standard_id=st.standard_id AND a.valid_from<=CONVERT(date,@Now))
                         ORDER BY CASE WHEN st.standard_id=prior.standard_id THEN 0 ELSE 1 END,st.standard_id DESC) applicable
            WHERE s.company_id=@CompanyId ORDER BY s.stock_id;
            OPEN listings;
            FETCH NEXT FROM listings INTO @StockId,@Ticker,@StandardId;
            WHILE @@FETCH_STATUS=0
            BEGIN
                IF @StandardId IS NULL
                    SET @BlockReason = N'No active standard with rules and a recorded activity breakdown.';
                ELSE
                    EXEC dbo.EvaluateStockListing @ActorId,@StockId,@StatementId,@StandardId,NULL,1,
                        @ResultId OUTPUT,@BlockCode OUTPUT,@BlockReason OUTPUT;

                IF @BlockReason IS NULL
                    SET @ScreenedCount = @ScreenedCount + 1;
                ELSE IF LEN(COALESCE(@ScreeningNote,N'')) + LEN(@Ticker) + LEN(@BlockReason) + 3 <= 400
                    SET @ScreeningNote = CONCAT(COALESCE(@ScreeningNote + N' ',N''),@Ticker,N': ',@BlockReason);

                FETCH NEXT FROM listings INTO @StockId,@Ticker,@StandardId;
            END;
            CLOSE listings;
            DEALLOCATE listings;
            SET @SkippedCount = @SkippedCount - @ScreenedCount;
        END;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.StaffActivities
    @ActorId int, @CompanyId int = NULL, @StandardId int = NULL, @Classification nvarchar(12) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId;
    SELECT a.*, c.name AS company, b.name AS activity, b.description, st.name AS standard_name, st.version AS standard_version
    FROM dbo.Company_Activity a JOIN dbo.Company c ON c.company_id = a.company_id JOIN dbo.Business_Activity b ON b.activity_id = a.activity_id
    JOIN dbo.Compliance_Standard st ON st.standard_id = a.standard_id
    WHERE (@CompanyId IS NULL OR a.company_id = @CompanyId) AND (@StandardId IS NULL OR a.standard_id = @StandardId)
        AND (@Classification IS NULL OR a.classification = @Classification)
    ORDER BY a.company_id, a.standard_id, a.version_no DESC, a.company_activity_id;
END;
GO
CREATE OR ALTER PROCEDURE dbo.ScholarVersionActivity
    @ActorId int, @CompanyId int, @StandardId int, @ActivityId int, @RevenueShare decimal(9,4), @Classification nvarchar(12), @ValidFrom date
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Sharia Analyst';
    IF @RevenueShare IS NULL OR @RevenueShare < 0 OR @RevenueShare > 100 OR @Classification IS NULL OR @Classification NOT IN (N'Permitted', N'Doubtful', N'Prohibited')
        OR @ValidFrom IS NULL OR @ValidFrom < '20000101' OR @ValidFrom > CONVERT(date, SYSUTCDATETIME()) THROW 51017, 'Choose a valid share, classification and effective date.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM dbo.Company WITH (UPDLOCK, HOLDLOCK) WHERE company_id = @CompanyId AND active = 1) THROW 51014, 'Choose an active company.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Standard WITH (HOLDLOCK) WHERE standard_id = @StandardId AND active = 1) THROW 51006, 'Choose an active standard.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.Business_Activity WHERE activity_id = @ActivityId) THROW 51018, 'Unknown business activity.', 1;
        DECLARE @Version int = ISNULL((SELECT MAX(version_no) FROM dbo.Company_Activity WITH (UPDLOCK, HOLDLOCK) WHERE company_id = @CompanyId AND standard_id = @StandardId), 0);
        IF EXISTS (SELECT 1 FROM dbo.Company_Activity WHERE company_id = @CompanyId AND standard_id = @StandardId AND version_no = @Version AND valid_from > @ValidFrom)
            THROW 51019, 'New activity snapshot cannot precede the current snapshot.', 1;
        DECLARE @Snapshot TABLE (activity_id int, revenue_share decimal(9,4), classification nvarchar(12));
        INSERT @Snapshot SELECT activity_id, revenue_share, classification FROM dbo.Company_Activity
        WHERE company_id = @CompanyId AND standard_id = @StandardId AND version_no = @Version AND activity_id <> @ActivityId;
        INSERT @Snapshot VALUES (@ActivityId, @RevenueShare, @Classification);
        IF (SELECT SUM(revenue_share) FROM @Snapshot) <> 100 THROW 51010, 'Current activity snapshot must total 100 percent.', 1;
        INSERT dbo.Company_Activity(company_id, activity_id, standard_id, revenue_share, classification, valid_from, version_no)
        SELECT @CompanyId, activity_id, @StandardId, revenue_share, classification, @ValidFrom, @Version + 1 FROM @Snapshot;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
-- A whole snapshot makes adding a positive-share activity explicit: redistribute
-- the existing shares in the same request. Historical result links stay intact.
IF TYPE_ID(N'dbo.ActivitySnapshotInput') IS NULL
    EXEC(N'CREATE TYPE dbo.ActivitySnapshotInput AS TABLE (
        Name nvarchar(150) NOT NULL,
        Description nvarchar(1000) NOT NULL,
        RevenueShare decimal(9,4) NOT NULL,
        Classification nvarchar(12) NOT NULL
    )');
GO
CREATE OR ALTER PROCEDURE dbo.ScholarSaveActivitySnapshot
    @ActorId int, @CompanyId int, @StandardId int, @ValidFrom date, @Rows dbo.ActivitySnapshotInput READONLY, @ExpectedVersion int = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Sharia Analyst';
    IF @ValidFrom IS NULL OR @ValidFrom < '20000101' OR @ValidFrom > CONVERT(date, SYSUTCDATETIME())
        THROW 51017, 'Use an activity date from 2000 through today.', 1;
    IF NOT EXISTS (SELECT 1 FROM @Rows) OR (SELECT SUM(RevenueShare) FROM @Rows) <> 100
        OR EXISTS (SELECT 1 FROM @Rows WHERE RevenueShare < 0 OR RevenueShare > 100
            OR Classification NOT IN (N'Permitted', N'Doubtful', N'Prohibited') OR LEN(TRIM(Name)) = 0 OR LEN(TRIM(Description)) = 0)
        THROW 51010, 'Complete activity snapshot needs valid descriptions and shares totaling 100 percent.', 1;
    IF EXISTS (SELECT TRIM(Name) FROM @Rows GROUP BY TRIM(Name) HAVING COUNT(*) > 1)
        THROW 51038, 'Each business activity can appear once per snapshot.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM dbo.Company WITH (UPDLOCK, HOLDLOCK) WHERE company_id = @CompanyId AND active = 1) THROW 51014, 'Choose an active company.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Standard WITH (HOLDLOCK) WHERE standard_id = @StandardId AND active = 1) THROW 51006, 'Choose an active standard.', 1;
        DECLARE @Version int = ISNULL((SELECT MAX(version_no) FROM dbo.Company_Activity WITH (UPDLOCK, HOLDLOCK) WHERE company_id = @CompanyId AND standard_id = @StandardId), 0);
        IF EXISTS (SELECT 1 FROM dbo.Company_Activity WHERE company_id = @CompanyId AND standard_id = @StandardId AND version_no = @Version AND valid_from > @ValidFrom)
            THROW 51019, 'New activity snapshot cannot precede the current snapshot.', 1;
        IF @ExpectedVersion IS NOT NULL AND @ExpectedVersion <> @Version
            THROW 51041, 'The activity breakdown changed after this page opened. Reload it before saving a new version.', 1;
        -- Reusing a definition must preserve its historical descriptive meaning.
        IF EXISTS (SELECT 1 FROM @Rows r JOIN dbo.Business_Activity b ON b.name = TRIM(r.Name) WHERE b.description <> TRIM(r.Description))
            THROW 51039, 'An existing activity name has another description; use a new descriptive name.', 1;
        INSERT dbo.Business_Activity(name, description)
        SELECT TRIM(r.Name), TRIM(r.Description) FROM @Rows r
        WHERE NOT EXISTS (SELECT 1 FROM dbo.Business_Activity b WITH (UPDLOCK, HOLDLOCK) WHERE b.name = TRIM(r.Name));
        INSERT dbo.Company_Activity(company_id, activity_id, standard_id, revenue_share, classification, valid_from, version_no)
        SELECT @CompanyId, b.activity_id, @StandardId, r.RevenueShare, r.Classification, @ValidFrom, @Version + 1
        FROM @Rows r JOIN dbo.Business_Activity b ON b.name = TRIM(r.Name);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.StaffStandards @ActorId int, @StandardId int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId;
    SELECT * FROM dbo.Compliance_Standard WHERE @StandardId IS NULL OR standard_id = @StandardId ORDER BY name, version;
    SELECT cr.*, md.name AS metric, md.unit, u.full_name AS author FROM dbo.Compliance_Rule cr
    JOIN dbo.Metric_Definition md ON md.metric_definition_id = cr.metric_definition_id JOIN dbo.[User] u ON u.user_id = cr.created_by_user_id
    WHERE @StandardId IS NULL OR cr.standard_id = @StandardId ORDER BY cr.standard_id, cr.rule_id;
    SELECT TOP (50) r.*, s.ticker, c.name AS company, u.full_name AS analyst FROM dbo.Ruling r
    JOIN dbo.Compliance_Result x ON x.result_id = r.result_id JOIN dbo.Stock s ON s.stock_id = x.stock_id
    JOIN dbo.Company c ON c.company_id = s.company_id JOIN dbo.[User] u ON u.user_id = r.analyst_user_id
    WHERE @StandardId IS NULL OR x.standard_id = @StandardId ORDER BY r.decided_at DESC, r.ruling_id DESC;
END;
GO
CREATE OR ALTER PROCEDURE dbo.ScholarNewStandard
    @ActorId int, @Name nvarchar(80), @Version nvarchar(30), @StandardId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Sharia Analyst';
    SET @Name = TRIM(@Name); SET @Version = TRIM(@Version);
    IF @Name IS NULL OR @Name = N'' OR @Version IS NULL OR @Version = N'' THROW 51020, 'Standard name and version are required.', 1;
    INSERT dbo.Compliance_Standard(name, version, active) VALUES (@Name, @Version, 0);
    SET @StandardId = CONVERT(int, SCOPE_IDENTITY());
END;
GO
CREATE OR ALTER PROCEDURE dbo.ScholarAddRule
    @ActorId int, @StandardId int, @MetricId int, @Operator varchar(2), @Threshold decimal(19,4), @RuleId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Sharia Analyst';
    IF @Operator IS NULL OR @Operator NOT IN ('<=', '>=', '<', '>', '=') OR @Threshold IS NULL OR @Threshold < 0 THROW 51021, 'Choose a comparison and nonnegative threshold.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Standard WITH (UPDLOCK, HOLDLOCK) WHERE standard_id = @StandardId) THROW 51022, 'Unknown standard.', 1;
        IF EXISTS (SELECT 1 FROM dbo.Compliance_Result WITH (HOLDLOCK) WHERE standard_id = @StandardId)
            OR EXISTS (SELECT 1 FROM dbo.Company_Activity WITH (HOLDLOCK) WHERE standard_id = @StandardId)
            THROW 51023, 'Used standard versions are immutable. Create a new version.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.Metric_Definition WHERE metric_definition_id = @MetricId) THROW 51024, 'Unknown metric.', 1;
        INSERT dbo.Compliance_Rule(standard_id, metric_definition_id, threshold, operator, active, created_by_user_id)
        VALUES (@StandardId, @MetricId, @Threshold, @Operator, 1, @ActorId);
        SET @RuleId = CONVERT(int, SCOPE_IDENTITY());
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminUsers
    @ActorId int, @Search nvarchar(254) = N'', @Role nvarchar(20) = NULL, @Status nvarchar(12) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SELECT user_id, email, role, account_status, full_name, risk_level, created_at FROM dbo.[User]
    WHERE (email LIKE N'%' + @Search + N'%' OR full_name LIKE N'%' + @Search + N'%')
        AND (@Role IS NULL OR role = @Role) AND (@Status IS NULL OR account_status = @Status)
    ORDER BY created_at DESC, user_id;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminCreateUser
    @ActorId int, @Email nvarchar(254), @FullName nvarchar(100), @Role nvarchar(20), @RiskLevel nvarchar(6) = NULL, @UserId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SET @Email = LOWER(TRIM(@Email)); SET @FullName = TRIM(@FullName);
    IF @Email IS NULL OR @Email NOT LIKE N'%_@_%._%' OR @FullName IS NULL OR LEN(@FullName) < 2 THROW 51025, 'Enter a name and valid email format.', 1;
    IF @Role IS NULL OR @Role NOT IN (N'Investor', N'Sharia Analyst', N'Admin')
        OR (@RiskLevel IS NOT NULL AND (@Role <> N'Investor' OR @RiskLevel NOT IN (N'Low', N'Medium', N'High'))) THROW 51026, 'Invalid role or investor risk level.', 1;
    INSERT dbo.[User](email, password_hash, role, account_status, full_name, risk_level)
    VALUES (@Email, N'!NO-LOGIN-SYNTHETIC-METADATA!', @Role, N'Active', @FullName, @RiskLevel);
    SET @UserId = CONVERT(int, SCOPE_IDENTITY());
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminEditUser
    @ActorId int, @UserId int, @FullName nvarchar(100), @Role nvarchar(20), @Status nvarchar(12), @RiskLevel nvarchar(6) = NULL, @Email nvarchar(254) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SET @FullName = TRIM(@FullName);
    IF @Email IS NOT NULL
    BEGIN
        SET @Email = LOWER(TRIM(@Email));
        IF @Email NOT LIKE N'%_@_%._%' THROW 51025, 'Enter a valid email format.', 1;
    END;
    IF @FullName IS NULL OR LEN(@FullName) < 2 OR @Role IS NULL OR @Role NOT IN (N'Investor', N'Sharia Analyst', N'Admin')
        OR @Status IS NULL OR @Status NOT IN (N'Active', N'Suspended')
        OR (@RiskLevel IS NOT NULL AND (@Role <> N'Investor' OR @RiskLevel NOT IN (N'Low', N'Medium', N'High'))) THROW 51026, 'Invalid profile, role, state or risk level.', 1;
    IF @ActorId = @UserId AND (@Role <> N'Admin' OR @Status <> N'Active') THROW 51027, 'An Admin cannot remove their own active Admin role.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM dbo.[User] WITH (UPDLOCK, HOLDLOCK) WHERE user_id = @UserId) THROW 51028, 'Unknown user.', 1;
        IF @Role <> N'Investor' AND (EXISTS (SELECT 1 FROM dbo.Portfolio WHERE owner_user_id = @UserId)
            OR EXISTS (SELECT 1 FROM dbo.Alert WHERE recipient_user_id = @UserId) OR EXISTS (SELECT 1 FROM dbo.Report WHERE requester_user_id = @UserId))
            THROW 51029, 'Investor ownership and history prevent this role change.', 1;
        IF @Role <> N'Sharia Analyst' AND (EXISTS (SELECT 1 FROM dbo.Ruling WHERE analyst_user_id = @UserId)
            OR EXISTS (SELECT 1 FROM dbo.Compliance_Rule WHERE created_by_user_id = @UserId)
            OR EXISTS (SELECT 1 FROM dbo.Financial_Statement WHERE submitted_by_user_id = @UserId)
            OR EXISTS (SELECT 1 FROM dbo.Compliance_Result WHERE triggered_by_user_id = @UserId))
            THROW 51030, 'Scholar-authored history prevents this role change.', 1;
        UPDATE dbo.[User] SET full_name = @FullName, email = COALESCE(@Email, email), role = @Role, account_status = @Status, risk_level = @RiskLevel WHERE user_id = @UserId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminCompanies @ActorId int, @Search nvarchar(150) = N''
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SELECT c.*, s.name AS sector, merged.name AS merged_into_company, (SELECT COUNT(*) FROM dbo.Stock x WHERE x.company_id = c.company_id) AS listings
    FROM dbo.Company c JOIN dbo.Sector s ON s.sector_id = c.sector_id LEFT JOIN dbo.Company merged ON merged.company_id = c.merged_into_company_id
    WHERE c.name LIKE N'%' + @Search + N'%' ORDER BY c.name;
    SELECT s.*, merged.name AS merged_into_sector, (SELECT COUNT(*) FROM dbo.Company c WHERE c.sector_id = s.sector_id) AS companies
    FROM dbo.Sector s LEFT JOIN dbo.Sector merged ON merged.sector_id = s.merged_into_sector_id ORDER BY s.name;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminAddSector @ActorId int, @Name nvarchar(100), @SectorId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SET @Name = TRIM(@Name);
    IF @Name IS NULL OR @Name = N'' THROW 51031, 'Sector name is required.', 1;
    INSERT dbo.Sector(name) VALUES (@Name);
    SET @SectorId = CONVERT(int, SCOPE_IDENTITY());
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminAddCompany @ActorId int, @SectorId int, @Name nvarchar(150), @CompanyId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SET @Name = TRIM(@Name);
    IF @Name IS NULL OR @Name = N'' THROW 51032, 'Company name is required.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM dbo.Sector WITH (HOLDLOCK) WHERE sector_id = @SectorId AND active = 1) THROW 51033, 'Choose an active sector.', 1;
        INSERT dbo.Company(sector_id, name) VALUES (@SectorId, @Name);
        SET @CompanyId = CONVERT(int, SCOPE_IDENTITY());
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminMergeSectors @ActorId int, @SourceSectorId int, @TargetSectorId int
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    IF @SourceSectorId IS NULL OR @TargetSectorId IS NULL OR @SourceSectorId = @TargetSectorId THROW 51034, 'Choose two distinct active sectors.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF (SELECT COUNT(*) FROM dbo.Sector WITH (UPDLOCK, HOLDLOCK) WHERE sector_id IN (@SourceSectorId, @TargetSectorId) AND active = 1 AND merged_into_sector_id IS NULL) <> 2
            THROW 51034, 'Choose two distinct active sectors.', 1;
        UPDATE dbo.Company SET sector_id = @TargetSectorId WHERE sector_id = @SourceSectorId;
        UPDATE dbo.Sector SET active = 0, merged_into_sector_id = @TargetSectorId WHERE sector_id = @SourceSectorId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminStocks @ActorId int, @StockId int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SELECT s.*, c.name AS company, q.price, q.as_of_timestamp, q.source FROM dbo.Stock s JOIN dbo.Company c ON c.company_id = s.company_id
    OUTER APPLY (SELECT TOP (1) * FROM dbo.Price_Quote x WHERE x.stock_id = s.stock_id ORDER BY as_of_timestamp DESC, price_quote_id DESC) q
    WHERE @StockId IS NULL OR s.stock_id = @StockId ORDER BY s.ticker;
    SELECT * FROM dbo.Price_Quote WHERE @StockId IS NULL OR stock_id = @StockId ORDER BY stock_id, as_of_timestamp DESC, price_quote_id DESC;
    SELECT company_id, name FROM dbo.Company WHERE active = 1 ORDER BY name;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminAddStock @ActorId int, @CompanyId int, @Ticker nvarchar(16), @StockId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SET @Ticker = UPPER(TRIM(@Ticker));
    IF @Ticker IS NULL OR LEN(@Ticker) NOT BETWEEN 1 AND 10 OR @Ticker COLLATE Latin1_General_100_BIN2 LIKE N'%[^A-Z0-9]%'
        OR LEFT(@Ticker, 1) COLLATE Latin1_General_100_BIN2 NOT LIKE N'[A-Z]' THROW 51035, 'Ticker needs a letter followed by letters or digits, at most ten characters.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM dbo.Company WITH (HOLDLOCK) WHERE company_id = @CompanyId AND active = 1) THROW 51014, 'Choose an active company.', 1;
        INSERT dbo.Stock(company_id, ticker, current_status) VALUES (@CompanyId, @Ticker, N'Under review');
        SET @StockId = CONVERT(int, SCOPE_IDENTITY());
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminAddQuote
    @ActorId int, @StockId int, @Price decimal(19,4), @AsOf datetime2(0), @Source nvarchar(100), @QuoteId int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SET @Source = TRIM(@Source);
    IF @Price IS NULL OR @Price < 0.01 OR @Price > 999999999.99 OR ROUND(@Price, 2) <> @Price
        OR @AsOf IS NULL OR @AsOf < '20000101' OR @AsOf > SYSUTCDATETIME()
        OR @Source IS NULL OR @Source NOT IN (N'Exchange feed', N'Manual entry')
        THROW 51036, 'Use a price with two decimals, a date from 2000 through now, and a supported source.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Stock WHERE stock_id = @StockId) THROW 51037, 'Unknown stock.', 1;
    INSERT dbo.Price_Quote(stock_id, price, as_of_timestamp, source) VALUES (@StockId, @Price, @AsOf, @Source);
    SET @QuoteId = CONVERT(int, SCOPE_IDENTITY());
END;
GO
-- Read examples (IDs from seed.sql):
-- EXEC dbo.StaffReviewQueue @ActorId=41, @Search=N'Sample', @FailedOnly=1;
-- EXEC dbo.StaffResult @ActorId=41, @ResultId=42;
-- EXEC dbo.StaffActivities @ActorId=41, @CompanyId=1, @StandardId=2;
-- EXEC dbo.StaffStatements @ActorId=41, @CompanyId=1;
-- EXEC dbo.StaffStandards @ActorId=43, @StandardId=2; -- Admin oversight is read-only.
-- EXEC dbo.AdminUsers @ActorId=43, @Role=N'Investor', @Status=N'Active';
-- EXEC dbo.AdminCompanies @ActorId=43;
-- EXEC dbo.AdminStocks @ActorId=43, @StockId=1;
-- Writes: run only in a disposable test database, or inside a transaction you roll back.
-- EXEC dbo.ScholarRuling @ActorId=41,@ResultId=42,@Action=N'override',@Justification=N'Fictional review with sufficient explanation.';
-- EXEC dbo.ScholarManualScreen @ActorId=41,@StockId=1,@StatementId=41,@StandardId=2;
-- EXEC dbo.ScholarAddStatement @ActorId=41,@CompanyId=1,@PeriodEnd='20260630',@TotalAssets=1000,@TotalDebt=200,@CashDeposits=100,@LiquidAssets=300,@TotalRevenue=500,@NonCompliantIncome=10,@CorrectedFrom=41,@DebtRatio=20,@DepositRatio=10,@IncomeRatio=2,@LiquidityRatio=30;
-- EXEC dbo.ScholarVersionActivity @ActorId=41,@CompanyId=1,@StandardId=2,@ActivityId=1,@RevenueShare=80,@Classification=N'Permitted',@ValidFrom='20261209';
-- EXEC dbo.ScholarNewStandard @ActorId=41,@Name=N'Mizan Sample',@Version=N'2027';
-- EXEC dbo.ScholarAddRule @ActorId=41,@StandardId=3,@MetricId=7,@Operator='<=',@Threshold=33;
-- EXEC dbo.AdminCreateUser @ActorId=43,@Email=N'demo.new@example.invalid',@FullName=N'Fictional Investor',@Role=N'Investor',@RiskLevel=N'Low';
-- EXEC dbo.AdminEditUser @ActorId=43,@UserId=44,@FullName=N'Fictional Investor',@Role=N'Investor',@Status=N'Active';
-- EXEC dbo.AdminAddSector @ActorId=43,@Name=N'Sample sector';
-- EXEC dbo.AdminAddCompany @ActorId=43,@SectorId=1,@Name=N'Fictional new company';
-- EXEC dbo.AdminMergeSectors @ActorId=43,@SourceSectorId=1,@TargetSectorId=2;
-- EXEC dbo.AdminAddStock @ActorId=43,@CompanyId=1,@Ticker=N'DEMO';
-- EXEC dbo.AdminAddQuote @ActorId=43,@StockId=1,@Price=21.25,@AsOf='20261210',@Source=N'Manual entry';

-- Full activity replacement example (also valid for adding a new description):
-- DECLARE @Rows dbo.ActivitySnapshotInput;
-- INSERT @Rows VALUES (N'Fictional manufacturing',N'Fictional manufacturing activity',80,N'Permitted'),
--     (N'Fictional leasing',N'Fictional leasing activity',20,N'Doubtful');
-- EXEC dbo.ScholarSaveActivitySnapshot @ActorId=41,@CompanyId=1,@StandardId=2,@ValidFrom='20261209',@Rows=@Rows;
-- A future UI adapter must submit the complete redistributed breakdown; this
-- Phase 1 SQL does not add controls or connect the single-row preview form.
