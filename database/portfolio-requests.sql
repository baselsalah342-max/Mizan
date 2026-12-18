SET QUOTED_IDENTIFIER ON;
-- Upgrade an existing Mizan database before reinstalling queries.sql.
-- Existing recorded transactions have no request key and remain unchanged.
IF COL_LENGTH(N'dbo.[Transaction]', N'request_id') IS NULL
    ALTER TABLE dbo.[Transaction] ADD request_id uniqueidentifier NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.[Transaction]') AND name = N'UX_Transaction_Request')
    CREATE UNIQUE INDEX UX_Transaction_Request ON dbo.[Transaction](portfolio_id, request_id)
        WHERE request_id IS NOT NULL;
GO
