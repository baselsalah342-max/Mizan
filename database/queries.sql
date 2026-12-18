-- Mizan Phase 1 application SQL. Install after schema.sql and seed.sql.
-- Assembled from database/fragments/investor.sql and staff.sql.
-- Examples are comments; installation performs no application writes.
-- Real authentication and Razor Pages integration are separate assignments.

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
