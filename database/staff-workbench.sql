-- Phase 2 staff selectors and managerial reporting.
CREATE OR ALTER PROCEDURE dbo.StaffWorkbench @ActorId int, @StockId int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId;
    SELECT company_id, name FROM dbo.Company WHERE active = 1 ORDER BY name;
    SELECT s.stock_id, s.ticker, c.name AS company, q.price, q.as_of_timestamp
    FROM dbo.Stock s JOIN dbo.Company c ON c.company_id = s.company_id
    OUTER APPLY (SELECT TOP (1) price, as_of_timestamp FROM dbo.Price_Quote
                 WHERE stock_id = s.stock_id ORDER BY as_of_timestamp DESC, price_quote_id DESC) q
    WHERE c.active = 1 ORDER BY s.ticker;
    SELECT standard_id, name, version, active FROM dbo.Compliance_Standard ORDER BY active DESC, name, version;
    SELECT f.statement_id, f.period_end, f.version_no, f.company_id
    FROM dbo.Financial_Statement f JOIN dbo.Stock s ON s.company_id = f.company_id
    WHERE s.stock_id = @StockId AND f.archived_at IS NULL ORDER BY f.period_end DESC, f.version_no DESC;
    SELECT metric_definition_id, name, unit FROM dbo.Metric_Definition ORDER BY name;
    SELECT TOP (10) r.result_id, s.ticker, c.name AS company, u.full_name AS analyst, r.evaluated_at, r.status
    FROM dbo.Compliance_Result r JOIN dbo.Stock s ON s.stock_id=r.stock_id
    JOIN dbo.Company c ON c.company_id=s.company_id JOIN dbo.[User] u ON u.user_id=r.triggered_by_user_id
    WHERE r.trigger_type='MANUAL' AND (@StockId IS NULL OR s.stock_id=@StockId)
    ORDER BY r.evaluated_at DESC,r.result_id DESC;
END;
GO
CREATE OR ALTER PROCEDURE dbo.ScholarActivateStandard @ActorId int, @StandardId int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Sharia Analyst';
    BEGIN TRANSACTION;
    DECLARE @Name nvarchar(80);
    -- Serialize publications, including selection of the current version of the same standard.
    SELECT @Name = name FROM dbo.Compliance_Standard WITH (TABLOCKX, HOLDLOCK) WHERE standard_id = @StandardId;
    IF @Name IS NULL THROW 51022, 'Unknown standard.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Compliance_Rule WHERE standard_id = @StandardId AND active = 1)
        THROW 51008, 'The standard needs active rules before publication.', 1;
    UPDATE dbo.Compliance_Standard SET active = CASE WHEN standard_id = @StandardId THEN 1 ELSE 0 END
    WHERE name = @Name;
    COMMIT;
END;
GO
CREATE OR ALTER PROCEDURE dbo.AdminAnalytics @ActorId int
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.StaffRequireRole @ActorId, N'Admin';
    SELECT (SELECT COUNT(*) FROM dbo.[User]) AS users,
           (SELECT COUNT(*) FROM dbo.[User] WHERE account_status = N'Suspended') AS suspended,
           (SELECT COUNT(*) FROM dbo.Company WHERE active = 1) AS companies,
           (SELECT COUNT(*) FROM dbo.Stock) AS listings,
           (SELECT COUNT(*) FROM dbo.Stock s
            OUTER APPLY (SELECT MAX(as_of_timestamp) AS latest FROM dbo.Price_Quote WHERE stock_id = s.stock_id) q
            WHERE q.latest IS NULL OR q.latest < DATEADD(day,-7,SYSUTCDATETIME())) AS stale_quotes;
    SELECT current_status, COUNT(*) AS listings FROM dbo.Stock GROUP BY current_status ORDER BY current_status;
    SELECT DATEFROMPARTS(YEAR(evaluated_at),MONTH(evaluated_at),1) AS month, status, COUNT(*) AS results
    FROM dbo.Compliance_Result
    WHERE evaluated_at >= DATEADD(month,-5,DATEFROMPARTS(YEAR(SYSUTCDATETIME()),MONTH(SYSUTCDATETIME()),1))
    GROUP BY DATEFROMPARTS(YEAR(evaluated_at),MONTH(evaluated_at),1), status ORDER BY month DESC, status;
END;
GO
