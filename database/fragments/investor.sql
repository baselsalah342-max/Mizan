-- Investor and stock-screen queries. Actor IDs are supplied by a trusted future
-- application identity, not authenticated by these procedures. No real sign-in.
-- Multiple SELECTs return separate result sets for the sections of each screen.
-- All example calls below are commented so installing queries never changes data.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.RequireInvestor @InvestorId int
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.[User] WHERE user_id = @InvestorId AND role = N'Investor' AND account_status = N'Active')
        THROW 51000, 'An active Investor is required.', 1;
END;
GO
-- /Stocks: EXEC dbo.StockScreener @Search=N'Nile', @Page=1;
CREATE OR ALTER PROCEDURE dbo.StockScreener
    @Search nvarchar(150) = NULL, @SectorId int = NULL,
    @Status nvarchar(20) = NULL, @StandardId int = NULL,
    @Page int = 1, @PageSize int = 20
AS
BEGIN
    SET NOCOUNT ON;
    IF @Page IS NULL OR @Page < 1 OR @Page > 100000 OR @PageSize IS NULL OR @PageSize NOT BETWEEN 1 AND 100
        THROW 51001, 'Choose a valid page and page size (1-100).', 1;
    IF @Status IS NOT NULL AND @Status NOT IN (N'Compliant', N'Non-compliant', N'Under review')
        THROW 51002, 'Unknown compliance status.', 1;
    IF @StandardId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Compliance_Standard WHERE standard_id = @StandardId)
        THROW 51003, 'Unknown standard.', 1;
    SELECT s.stock_id, s.ticker, c.name AS company, se.name AS sector,
           s.current_status AS cached_status, r.result_id, r.standard_id,
           COALESCE(r.status, s.current_status) AS status, q.price, q.as_of_timestamp,
           CAST((q.price - previous_quote.price) * 100 / NULLIF(previous_quote.price, 0) AS decimal(12,4)) AS change_percent,
           counts.rules_passed, counts.rules_total, COUNT(*) OVER () AS total_matches
    FROM dbo.Stock s
    JOIN dbo.Company c ON c.company_id = s.company_id
    JOIN dbo.Sector se ON se.sector_id = c.sector_id
    OUTER APPLY (SELECT TOP (1) cr.* FROM dbo.Compliance_Result cr
                 WHERE cr.stock_id = s.stock_id AND (@StandardId IS NULL OR cr.standard_id = @StandardId)
                 ORDER BY cr.evaluated_at DESC, cr.result_id DESC) r
    OUTER APPLY (SELECT TOP (1) pq.* FROM dbo.Price_Quote pq WHERE pq.stock_id = s.stock_id
                 ORDER BY pq.as_of_timestamp DESC, pq.price_quote_id DESC) q
    OUTER APPLY (SELECT TOP (1) pq.price FROM dbo.Price_Quote pq
                 WHERE pq.stock_id = s.stock_id AND (pq.as_of_timestamp < q.as_of_timestamp
                       OR (pq.as_of_timestamp = q.as_of_timestamp AND pq.price_quote_id < q.price_quote_id))
                 ORDER BY pq.as_of_timestamp DESC, pq.price_quote_id DESC) previous_quote
    OUTER APPLY (SELECT COUNT(*) AS rules_total, COALESCE(SUM(CAST(e.passed AS int)),0) AS rules_passed
                 FROM dbo.Rule_Evaluation e WHERE e.result_id = r.result_id) counts
    WHERE (@Search IS NULL OR s.ticker LIKE N'%' + @Search + N'%' OR c.name LIKE N'%' + @Search + N'%')
      AND (@SectorId IS NULL OR c.sector_id = @SectorId)
      AND (@StandardId IS NULL OR r.result_id IS NOT NULL)
      AND (@Status IS NULL OR COALESCE(r.status, s.current_status) = @Status)
    ORDER BY s.ticker, s.stock_id
    OFFSET (@Page - 1) * @PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
    SELECT sector_id, name FROM dbo.Sector WHERE active = 1 ORDER BY name;
    SELECT standard_id, name, version, active FROM dbo.Compliance_Standard ORDER BY active DESC, name, version;
END;
GO
-- /Stocks/Details: EXEC dbo.StockDetails @StockId=1;
CREATE OR ALTER PROCEDURE dbo.StockDetails @StockId int = NULL, @StandardId int = NULL, @Ticker nvarchar(16) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @StockId IS NULL AND @Ticker IS NOT NULL
        SELECT @StockId = stock_id FROM dbo.Stock WHERE ticker = @Ticker;
    IF NOT EXISTS (SELECT 1 FROM dbo.Stock WHERE stock_id = @StockId)
        THROW 51004, 'Unknown stock.', 1;
    IF @StandardId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Compliance_Standard WHERE standard_id = @StandardId)
        THROW 51003, 'Unknown standard.', 1;
    DECLARE @ResultId int = (SELECT TOP (1) result_id FROM dbo.Compliance_Result
        WHERE stock_id = @StockId AND (@StandardId IS NULL OR standard_id = @StandardId)
        ORDER BY evaluated_at DESC, result_id DESC);
    SELECT s.stock_id, s.ticker, c.company_id, c.name AS company, se.name AS sector,
           s.current_status, q.price AS latest_price, q.as_of_timestamp,
           r.result_id, r.evaluated_at, r.automated_outcome, r.status, r.reason_summary,
           st.name AS standard, st.version, fs.statement_id, fs.period_end, fs.version_no,
           used_quote.price AS screening_price, used_quote.as_of_timestamp AS screening_quote_at
    FROM dbo.Stock s JOIN dbo.Company c ON c.company_id = s.company_id
    JOIN dbo.Sector se ON se.sector_id = c.sector_id
    LEFT JOIN dbo.Compliance_Result r ON r.result_id = @ResultId
    LEFT JOIN dbo.Compliance_Standard st ON st.standard_id = r.standard_id
    LEFT JOIN dbo.Financial_Statement fs ON fs.statement_id = r.statement_id
    LEFT JOIN dbo.Price_Quote used_quote ON used_quote.price_quote_id = r.price_quote_id
    OUTER APPLY (SELECT TOP (1) price, as_of_timestamp FROM dbo.Price_Quote WHERE stock_id = s.stock_id
                 ORDER BY as_of_timestamp DESC, price_quote_id DESC) q
    WHERE s.stock_id = @StockId;
    SELECT e.rule_id, m.name AS metric, m.unit, e.measured_value, cr.operator, cr.threshold, e.passed
    FROM dbo.Rule_Evaluation e JOIN dbo.Compliance_Rule cr ON cr.rule_id = e.rule_id
    JOIN dbo.Metric_Definition m ON m.metric_definition_id = cr.metric_definition_id
    WHERE e.result_id = @ResultId ORDER BY e.rule_id;
    SELECT ca.company_activity_id, a.name, a.description, ca.revenue_share, ca.classification, ca.version_no, ca.valid_from
    FROM dbo.Compliance_Result_Activity ra JOIN dbo.Company_Activity ca ON ca.company_activity_id = ra.company_activity_id
    JOIN dbo.Business_Activity a ON a.activity_id = ca.activity_id
    WHERE ra.result_id = @ResultId ORDER BY ca.company_activity_id;
    SELECT ru.ruling_id, u.full_name AS scholar, ru.decision, ru.justification, ru.decided_at
    FROM dbo.Ruling ru JOIN dbo.[User] u ON u.user_id = ru.analyst_user_id
    JOIN dbo.Compliance_Result r ON r.result_id = ru.result_id
    WHERE r.stock_id = @StockId AND (@StandardId IS NULL OR r.standard_id = @StandardId)
    ORDER BY ru.decided_at DESC, ru.ruling_id DESC;
END;
GO
-- /Portfolios: EXEC dbo.InvestorPortfolios @InvestorId=1;
CREATE OR ALTER PROCEDURE dbo.InvestorPortfolios @InvestorId int
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    SELECT p.portfolio_id, p.name, p.created_at,
           COUNT(CASE WHEN h.quantity > 0 THEN 1 END) AS holding_count,
           COALESCE(SUM(h.quantity * q.price),0) AS market_value,
           COALESCE(SUM(CASE WHEN s.current_status = N'Compliant' THEN h.quantity * q.price ELSE 0 END),0) AS compliant_value,
           CAST(100 * SUM(CASE WHEN s.current_status = N'Compliant' THEN h.quantity * q.price ELSE 0 END)
                 / NULLIF(SUM(h.quantity * q.price),0) AS decimal(9,4)) AS compliant_percent,
           COUNT(CASE WHEN h.quantity > 0 AND q.price IS NULL THEN 1 END) AS unpriced_holdings
    FROM dbo.Portfolio p LEFT JOIN dbo.Portfolio_Holding h ON h.portfolio_id = p.portfolio_id
    LEFT JOIN dbo.Stock s ON s.stock_id = h.stock_id
    OUTER APPLY (SELECT TOP (1) price FROM dbo.Price_Quote WHERE stock_id = h.stock_id
                 ORDER BY as_of_timestamp DESC, price_quote_id DESC) q
    WHERE p.owner_user_id = @InvestorId
    GROUP BY p.portfolio_id, p.name, p.created_at ORDER BY p.created_at DESC, p.portfolio_id;
END;
GO
-- /Investor: EXEC dbo.InvestorDashboard @InvestorId=1;
CREATE OR ALTER PROCEDURE dbo.InvestorDashboard @InvestorId int
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    EXEC dbo.InvestorPortfolios @InvestorId;
    SELECT s.current_status, COUNT(*) AS holding_count, SUM(h.quantity * q.price) AS market_value,
           COUNT(CASE WHEN q.price IS NULL THEN 1 END) AS unpriced_holdings,
           SUM(CASE WHEN q.price IS NOT NULL THEN h.quantity * h.avg_purchase_price END) AS priced_cost_basis
    FROM dbo.Portfolio p JOIN dbo.Portfolio_Holding h ON h.portfolio_id = p.portfolio_id AND h.quantity > 0
    JOIN dbo.Stock s ON s.stock_id = h.stock_id
    OUTER APPLY (SELECT TOP (1) price FROM dbo.Price_Quote WHERE stock_id = h.stock_id
                 ORDER BY as_of_timestamp DESC, price_quote_id DESC) q
    WHERE p.owner_user_id = @InvestorId GROUP BY s.current_status;
    SELECT p.portfolio_id, p.name AS portfolio, s.stock_id, s.ticker, s.current_status, h.quantity * q.price AS market_value
    FROM dbo.Portfolio p JOIN dbo.Portfolio_Holding h ON h.portfolio_id = p.portfolio_id AND h.quantity > 0
    JOIN dbo.Stock s ON s.stock_id = h.stock_id
    OUTER APPLY (SELECT TOP (1) price FROM dbo.Price_Quote WHERE stock_id = h.stock_id
                 ORDER BY as_of_timestamp DESC, price_quote_id DESC) q
    WHERE p.owner_user_id = @InvestorId AND s.current_status <> N'Compliant'
    ORDER BY p.portfolio_id, s.ticker;
    SELECT TOP (5) t.transaction_id, t.transacted_at, s.ticker, t.type, t.quantity, t.unit_price, p.name AS portfolio, p.portfolio_id
    FROM dbo.[Transaction] t JOIN dbo.Portfolio p ON p.portfolio_id = t.portfolio_id
    JOIN dbo.Stock s ON s.stock_id = t.stock_id WHERE p.owner_user_id = @InvestorId
    ORDER BY t.transacted_at DESC, t.transaction_id DESC;
    SELECT COUNT(*) AS open_alerts FROM dbo.Alert a JOIN dbo.Portfolio p ON p.portfolio_id = a.portfolio_id
    WHERE a.recipient_user_id = @InvestorId AND p.owner_user_id = @InvestorId AND a.state = 'open';
    SELECT COUNT(DISTINCT s.stock_id) AS needs_ruling
    FROM dbo.Portfolio p JOIN dbo.Portfolio_Holding h ON h.portfolio_id = p.portfolio_id AND h.quantity > 0
    JOIN dbo.Stock s ON s.stock_id = h.stock_id
    WHERE p.owner_user_id = @InvestorId AND s.current_status = N'Under review';
    SELECT standard_id, name, version FROM dbo.Compliance_Standard WHERE active = 1 ORDER BY standard_id;
END;
GO
-- /Portfolios/Details: EXEC dbo.InvestorPortfolioDetails @InvestorId=1,@PortfolioId=1;
CREATE OR ALTER PROCEDURE dbo.InvestorPortfolioDetails @InvestorId int, @PortfolioId int
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    IF NOT EXISTS (SELECT 1 FROM dbo.Portfolio WHERE portfolio_id = @PortfolioId AND owner_user_id = @InvestorId)
        THROW 51005, 'Portfolio is unavailable to this investor.', 1;
    SELECT portfolio_id, name, created_at FROM dbo.Portfolio WHERE portfolio_id = @PortfolioId;
    SELECT h.holding_id, s.stock_id, s.ticker, c.name AS company, h.quantity, h.avg_purchase_price,
           q.price AS latest_price, h.quantity * q.price AS market_value, s.current_status, h.closed_at
    FROM dbo.Portfolio_Holding h JOIN dbo.Stock s ON s.stock_id = h.stock_id
    JOIN dbo.Company c ON c.company_id = s.company_id
    OUTER APPLY (SELECT TOP (1) price FROM dbo.Price_Quote WHERE stock_id = h.stock_id
                 ORDER BY as_of_timestamp DESC, price_quote_id DESC) q
    WHERE h.portfolio_id = @PortfolioId ORDER BY h.quantity DESC, s.ticker;
    SELECT t.transaction_id, t.transacted_at, s.ticker, t.type, t.quantity, t.unit_price, t.holding_id
    FROM dbo.[Transaction] t JOIN dbo.Stock s ON s.stock_id = t.stock_id
    WHERE t.portfolio_id = @PortfolioId ORDER BY t.transacted_at DESC, t.transaction_id DESC;
    SELECT s.stock_id, s.ticker, s.current_status, q.price FROM dbo.Stock s
    OUTER APPLY (SELECT TOP (1) price FROM dbo.Price_Quote WHERE stock_id = s.stock_id
                 ORDER BY as_of_timestamp DESC, price_quote_id DESC) q ORDER BY s.ticker;
END;
GO
-- EXEC dbo.InvestorCreatePortfolio @InvestorId=1,@Name=N'Demo income';
CREATE OR ALTER PROCEDURE dbo.InvestorCreatePortfolio @InvestorId int, @Name nvarchar(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    SET @Name = LTRIM(RTRIM(@Name));
    IF @Name IS NULL OR LEN(@Name) NOT BETWEEN 2 AND 80 THROW 51006, 'Use a portfolio name of 2-80 characters.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        -- Lock the owner so two concurrent requests cannot create duplicate names.
        DECLARE @OwnerId int;
        SELECT @OwnerId = user_id FROM dbo.[User] WITH (UPDLOCK,HOLDLOCK)
        WHERE user_id = @InvestorId AND role = N'Investor' AND account_status = N'Active';
        IF @OwnerId IS NULL THROW 51000, 'An active Investor is required.', 1;
        IF EXISTS (SELECT 1 FROM dbo.Portfolio WHERE owner_user_id = @InvestorId AND name = @Name)
            THROW 51007, 'This investor already has a portfolio with that name.', 1;
        INSERT dbo.Portfolio(owner_user_id,name) VALUES(@InvestorId,@Name);
        SELECT CAST(SCOPE_IDENTITY() AS int) AS portfolio_id;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO
-- EXEC dbo.InvestorRecordTransaction 1,1,1,'BUY',2,20,'2026-12-09T12:00:00';
CREATE OR ALTER PROCEDURE dbo.InvestorRecordTransaction
    @InvestorId int, @PortfolioId int, @StockId int, @Type varchar(4),
    @Quantity decimal(19,4), @UnitPrice decimal(19,4), @TransactedAt datetime2(0),
    @RequestId uniqueidentifier = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    IF @Type IS NULL OR @Type NOT IN ('BUY','SELL') THROW 51008, 'Choose BUY or SELL.', 1;
    IF @Quantity IS NULL OR @Quantity <= 0 OR @Quantity > 1000000000 OR @UnitPrice IS NULL OR @UnitPrice < .01 OR @UnitPrice > 1000000000
        THROW 51009, 'Enter a positive quantity and price within the supported range.', 1;
    IF @TransactedAt IS NULL OR @TransactedAt > CAST(SYSUTCDATETIME() AS datetime2(0)) THROW 51010, 'A transaction cannot be dated in the future.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @CreatedAt datetime2(0), @LatestAt datetime2(0), @Status nvarchar(20),
                @HoldingId int, @OldQuantity decimal(19,4), @OldAverage decimal(19,4),
                @NewQuantity decimal(19,4), @NewAverage decimal(19,4);
        IF NOT EXISTS (SELECT 1 FROM dbo.[User] WITH (UPDLOCK,HOLDLOCK)
                       WHERE user_id = @InvestorId AND role = N'Investor' AND account_status = N'Active')
            THROW 51000, 'An active Investor is required.', 1;
        -- Serialize writes to a portfolio, including creation of a previously absent holding.
        SELECT @CreatedAt = created_at FROM dbo.Portfolio WITH (UPDLOCK,HOLDLOCK)
        WHERE portfolio_id = @PortfolioId AND owner_user_id = @InvestorId;
        IF @CreatedAt IS NULL THROW 51005, 'Portfolio is unavailable to this investor.', 1;
        -- A retry of a completed form returns the existing transaction before checking newer trades.
        DECLARE @RecordedId int;
        IF @RequestId IS NOT NULL
            SELECT @RecordedId = transaction_id FROM dbo.[Transaction] WHERE portfolio_id = @PortfolioId AND request_id = @RequestId;
        IF @RecordedId IS NOT NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.[Transaction] WHERE transaction_id = @RecordedId AND stock_id = @StockId
                           AND type = @Type AND quantity = @Quantity AND unit_price = @UnitPrice AND transacted_at = @TransactedAt)
                THROW 51021, 'This request already recorded a different transaction.', 1;
            SELECT t.transaction_id, t.holding_id, h.quantity, h.avg_purchase_price
            FROM dbo.[Transaction] t JOIN dbo.Portfolio_Holding h ON h.holding_id = t.holding_id
            WHERE t.transaction_id = @RecordedId;
            COMMIT;
            RETURN;
        END;
        SELECT @LatestAt = MAX(transacted_at) FROM dbo.[Transaction] WHERE portfolio_id = @PortfolioId;
        IF @TransactedAt < @CreatedAt OR @TransactedAt < @LatestAt
            THROW 51011, 'Append transactions on or after portfolio creation and its latest transaction.', 1;
        SELECT @Status = current_status FROM dbo.Stock WITH (UPDLOCK,HOLDLOCK) WHERE stock_id = @StockId;
        IF @Status IS NULL THROW 51004, 'Unknown stock.', 1;
        IF @Type = 'BUY' AND @Status = N'Non-compliant' THROW 51012, 'New non-compliant purchases are not allowed.', 1;
        SELECT @HoldingId = holding_id, @OldQuantity = quantity, @OldAverage = avg_purchase_price
        FROM dbo.Portfolio_Holding WHERE portfolio_id = @PortfolioId AND stock_id = @StockId;
        SET @OldQuantity = COALESCE(@OldQuantity,0);
        SET @OldAverage = COALESCE(@OldAverage,0);
        IF @Type = 'SELL' AND @Quantity > @OldQuantity THROW 51013, 'Cannot sell more than the holding quantity.', 1;
        SET @NewQuantity = @OldQuantity + CASE WHEN @Type = 'BUY' THEN @Quantity ELSE -@Quantity END;
        -- Sale leaves average cost unchanged; a reopened position starts at its new buy price.
        SET @NewAverage = CASE WHEN @NewQuantity = 0 THEN 0 WHEN @Type = 'SELL' THEN @OldAverage
            ELSE CAST((@OldQuantity * @OldAverage + @Quantity * @UnitPrice) / NULLIF(@NewQuantity,0) AS decimal(19,4)) END;
        IF @HoldingId IS NULL
        BEGIN
            INSERT dbo.Portfolio_Holding(portfolio_id,stock_id,quantity,avg_purchase_price)
            VALUES(@PortfolioId,@StockId,@NewQuantity,@NewAverage);
            SET @HoldingId = CAST(SCOPE_IDENTITY() AS int);
        END
        ELSE
            UPDATE dbo.Portfolio_Holding SET quantity = @NewQuantity, avg_purchase_price = @NewAverage,
                closed_at = CASE WHEN @NewQuantity = 0 THEN @TransactedAt ELSE NULL END WHERE holding_id = @HoldingId;
        INSERT dbo.[Transaction](portfolio_id,stock_id,type,quantity,unit_price,transacted_at,holding_id,request_id)
        VALUES(@PortfolioId,@StockId,@Type,@Quantity,@UnitPrice,@TransactedAt,@HoldingId,@RequestId);
        SELECT CAST(SCOPE_IDENTITY() AS int) AS transaction_id, @HoldingId AS holding_id,
               @NewQuantity AS quantity, @NewAverage AS avg_purchase_price;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO
-- Invoked at startup and periodically by the app. Scope an on-demand run to the signed-in investor.
CREATE OR ALTER PROCEDURE dbo.ArchiveDismissedAlerts @InvestorId int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now datetime2(0) = SYSUTCDATETIME();
    UPDATE a SET archived_at = @Now
    FROM dbo.Alert a JOIN dbo.Portfolio p ON p.portfolio_id=a.portfolio_id
    WHERE a.state='dismissed' AND a.archived_at IS NULL AND a.dismissed_at <= DATEADD(day,-30,@Now)
        AND (@InvestorId IS NULL OR (a.recipient_user_id=@InvestorId AND p.owner_user_id=@InvestorId));
END;
GO
-- /Alerts: EXEC dbo.InvestorAlerts 1,'open';
CREATE OR ALTER PROCEDURE dbo.InvestorAlerts @InvestorId int, @State varchar(9) = 'open'
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    IF @State IS NULL OR @State NOT IN ('open','handled','dismissed','archived') THROW 51014, 'Unknown alert state.', 1;
    EXEC dbo.ArchiveDismissedAlerts @InvestorId;
    SELECT a.alert_id, s.ticker, c.name AS company, p.portfolio_id, p.name AS portfolio,
           a.previous_status, a.new_status, a.created_at, a.state, a.handled_at, a.archived_at, a.dismissed_at
    FROM dbo.Alert a JOIN dbo.Portfolio p ON p.portfolio_id = a.portfolio_id AND p.owner_user_id = @InvestorId
    JOIN dbo.Compliance_Result r ON r.result_id = a.result_id JOIN dbo.Stock s ON s.stock_id = r.stock_id
    JOIN dbo.Company c ON c.company_id = s.company_id
    WHERE a.recipient_user_id=@InvestorId
        AND ((@State='archived' AND a.archived_at IS NOT NULL)
             OR (a.state=@State AND a.archived_at IS NULL))
    ORDER BY a.created_at DESC, a.alert_id DESC;
    SELECT view_state.state, COUNT(*) AS alert_count
    FROM dbo.Alert a JOIN dbo.Portfolio p ON p.portfolio_id=a.portfolio_id AND p.owner_user_id=@InvestorId
    CROSS APPLY (VALUES(CASE WHEN a.archived_at IS NOT NULL THEN 'archived' ELSE a.state END)) view_state(state)
    WHERE a.recipient_user_id=@InvestorId GROUP BY view_state.state;
END;
GO
-- EXEC dbo.InvestorSetAlertState 1,1,'handled';
CREATE OR ALTER PROCEDURE dbo.InvestorSetAlertState @InvestorId int, @AlertId int, @State varchar(9)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    IF @State IS NULL OR @State NOT IN ('handled','dismissed') THROW 51014, 'Choose handled or dismissed.', 1;
    DECLARE @Now datetime2(0) = SYSUTCDATETIME();
    UPDATE a SET state = @State,
        handled_at = CASE WHEN @State = 'handled' THEN @Now ELSE NULL END,
        dismissed_at = CASE WHEN @State = 'dismissed' THEN @Now ELSE NULL END
    FROM dbo.Alert a JOIN dbo.Portfolio p ON p.portfolio_id = a.portfolio_id
    WHERE a.alert_id = @AlertId AND a.recipient_user_id = @InvestorId AND p.owner_user_id = @InvestorId AND a.state = 'open';
    -- A retried action with the same state leaves the original timestamps intact.
    IF @@ROWCOUNT <> 1 AND NOT EXISTS (
        SELECT 1 FROM dbo.Alert a JOIN dbo.Portfolio p ON p.portfolio_id = a.portfolio_id
        WHERE a.alert_id = @AlertId AND a.recipient_user_id = @InvestorId
            AND p.owner_user_id = @InvestorId AND a.state = @State)
        THROW 51015, 'An owned open alert is required.', 1;
END;
GO
-- /Reports: EXEC dbo.InvestorReports 1;
CREATE OR ALTER PROCEDURE dbo.InvestorReports @InvestorId int
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    SELECT r.report_id, r.report_type, r.filter_parameters, r.generated_at,
           CASE WHEN r.portfolio_id IS NOT NULL THEN N'Portfolio' WHEN r.stock_id IS NOT NULL THEN N'Stock' ELSE N'Company' END AS scope,
           COALESCE(p.name,s.ticker,c.name) AS target, r.portfolio_id,r.stock_id,r.company_id
    FROM dbo.Report r LEFT JOIN dbo.Portfolio p ON p.portfolio_id = r.portfolio_id
    LEFT JOIN dbo.Stock s ON s.stock_id = r.stock_id LEFT JOIN dbo.Company c ON c.company_id = r.company_id
    WHERE r.requester_user_id = @InvestorId AND (r.portfolio_id IS NULL OR p.owner_user_id = @InvestorId)
    ORDER BY r.generated_at DESC,r.report_id DESC;
    SELECT portfolio_id,name FROM dbo.Portfolio WHERE owner_user_id = @InvestorId ORDER BY name;
    SELECT s.stock_id,s.ticker,c.name AS company
    FROM dbo.Stock s JOIN dbo.Company c ON c.company_id=s.company_id ORDER BY s.ticker;
    SELECT company_id,name FROM dbo.Company ORDER BY name;
END;
GO
-- EXEC dbo.InvestorCreateReport 1,N'Compliance summary',N'Rules and activities',@PortfolioId=1;
CREATE OR ALTER PROCEDURE dbo.InvestorCreateReport
    @InvestorId int, @ReportType nvarchar(30), @Include nvarchar(40),
    @PortfolioId int = NULL, @StockId int = NULL, @CompanyId int = NULL,
    @RequestId uniqueidentifier = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    IF @ReportType IS NULL OR @ReportType NOT IN (N'Compliance summary',N'Stock detail')
        THROW 51016, 'Unknown report type.', 1;
    IF @Include IS NULL OR @Include NOT IN (N'Rules and activities',N'Summary only') THROW 51017, 'Unknown report content option.', 1;
    IF (CASE WHEN @PortfolioId IS NULL THEN 0 ELSE 1 END + CASE WHEN @StockId IS NULL THEN 0 ELSE 1 END + CASE WHEN @CompanyId IS NULL THEN 0 ELSE 1 END) <> 1
        THROW 51018, 'Choose exactly one report scope.', 1;
    IF @PortfolioId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Portfolio WHERE portfolio_id = @PortfolioId AND owner_user_id = @InvestorId)
        THROW 51005, 'Portfolio is unavailable to this investor.', 1;
    IF @StockId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Stock WHERE stock_id = @StockId) THROW 51004, 'Unknown stock.', 1;
    IF @CompanyId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Company WHERE company_id = @CompanyId) THROW 51019, 'Unknown company.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM dbo.[User] WITH (UPDLOCK,HOLDLOCK)
                       WHERE user_id = @InvestorId AND role = N'Investor' AND account_status = N'Active')
            THROW 51000, 'An active Investor is required.', 1;
        DECLARE @SavedId int;
        IF @RequestId IS NOT NULL
            SELECT @SavedId = report_id FROM dbo.Report WHERE requester_user_id=@InvestorId AND request_id=@RequestId;

        IF @SavedId IS NULL
        BEGIN
            INSERT dbo.Report(requester_user_id,report_type,filter_parameters,portfolio_id,stock_id,company_id,request_id)
            VALUES(@InvestorId,@ReportType,@Include,@PortfolioId,@StockId,@CompanyId,@RequestId);
            SET @SavedId = CAST(SCOPE_IDENTITY() AS int);
        END
        ELSE IF NOT EXISTS (
            SELECT 1 FROM dbo.Report WHERE report_id=@SavedId AND report_type=@ReportType AND filter_parameters=@Include
                AND ISNULL(portfolio_id,0)=ISNULL(@PortfolioId,0) AND ISNULL(stock_id,0)=ISNULL(@StockId,0)
                AND ISNULL(company_id,0)=ISNULL(@CompanyId,0))
            THROW 51021, 'This request already created a report with different options.', 1;

        COMMIT;
        SELECT @SavedId AS report_id;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO
-- A saved selection is rendered as an HTML report using current scoped data.
-- EXEC dbo.InvestorReportData 1,1;
CREATE OR ALTER PROCEDURE dbo.InvestorReportData @InvestorId int, @ReportId int
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.RequireInvestor @InvestorId;
    DECLARE @PortfolioId int, @StockId int, @CompanyId int, @Include nvarchar(2000);
    IF NOT EXISTS (SELECT 1 FROM dbo.Report WHERE report_id = @ReportId AND requester_user_id = @InvestorId)
        THROW 51020, 'Report is unavailable to this investor.', 1;
    SELECT @PortfolioId=portfolio_id,@StockId=stock_id,@CompanyId=company_id,@Include=filter_parameters
    FROM dbo.Report WHERE report_id=@ReportId AND requester_user_id=@InvestorId;
    IF @PortfolioId IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.Portfolio WHERE portfolio_id=@PortfolioId AND owner_user_id=@InvestorId)
        THROW 51005, 'Portfolio is unavailable to this investor.', 1;
    SELECT r.report_id,r.report_type,r.filter_parameters,r.generated_at,r.portfolio_id,r.stock_id,r.company_id,
           CASE WHEN r.portfolio_id IS NOT NULL THEN N'Portfolio' WHEN r.stock_id IS NOT NULL THEN N'Stock' ELSE N'Company' END AS scope,
           COALESCE(p.name,s.ticker,c.name) AS target
    FROM dbo.Report r LEFT JOIN dbo.Portfolio p ON p.portfolio_id=r.portfolio_id
    LEFT JOIN dbo.Stock s ON s.stock_id=r.stock_id LEFT JOIN dbo.Company c ON c.company_id=r.company_id
    WHERE r.report_id=@ReportId AND r.requester_user_id=@InvestorId;
    DECLARE @Scope TABLE(stock_id int PRIMARY KEY,result_id int NULL,quantity decimal(19,4) NULL);
    INSERT @Scope(stock_id,result_id,quantity)
    SELECT s.stock_id,r.result_id,h.quantity
    FROM dbo.Stock s
    LEFT JOIN dbo.Portfolio_Holding h ON h.stock_id=s.stock_id AND h.portfolio_id=@PortfolioId AND h.quantity>0
    OUTER APPLY(SELECT TOP(1) result_id FROM dbo.Compliance_Result WHERE stock_id=s.stock_id
                ORDER BY evaluated_at DESC,result_id DESC)r
    WHERE (@PortfolioId IS NOT NULL AND h.holding_id IS NOT NULL) OR s.stock_id=@StockId OR s.company_id=@CompanyId;
    SELECT s.stock_id,s.ticker,c.name AS company,s.current_status,sc.quantity,q.price,
           sc.quantity*q.price AS market_value,cr.result_id,cr.evaluated_at,cr.status,cr.reason_summary,
           st.name AS standard,st.version
    FROM @Scope sc JOIN dbo.Stock s ON s.stock_id=sc.stock_id JOIN dbo.Company c ON c.company_id=s.company_id
    LEFT JOIN dbo.Compliance_Result cr ON cr.result_id=sc.result_id
    LEFT JOIN dbo.Compliance_Standard st ON st.standard_id=cr.standard_id
    OUTER APPLY(SELECT TOP(1) price FROM dbo.Price_Quote WHERE stock_id=s.stock_id
                ORDER BY as_of_timestamp DESC,price_quote_id DESC)q ORDER BY s.ticker;
    IF @Include=N'Rules and activities'
    BEGIN
        SELECT sc.stock_id,e.result_id,m.name AS metric,e.measured_value,r.operator,r.threshold,e.passed,m.unit
        FROM @Scope sc JOIN dbo.Rule_Evaluation e ON e.result_id=sc.result_id
        JOIN dbo.Compliance_Rule r ON r.rule_id=e.rule_id JOIN dbo.Metric_Definition m ON m.metric_definition_id=r.metric_definition_id
        ORDER BY sc.stock_id,e.rule_id;
        SELECT sc.stock_id,ra.result_id,a.name,ca.revenue_share,ca.classification,ca.version_no,ca.valid_from,a.description
        FROM @Scope sc JOIN dbo.Compliance_Result_Activity ra ON ra.result_id=sc.result_id
        JOIN dbo.Company_Activity ca ON ca.company_activity_id=ra.company_activity_id JOIN dbo.Business_Activity a ON a.activity_id=ca.activity_id
        ORDER BY sc.stock_id,ca.company_activity_id;
    END;
END;
GO
