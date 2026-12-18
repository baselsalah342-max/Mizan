SET QUOTED_IDENTIFIER ON;
-- Upgrade existing databases before reinstalling queries.sql.
IF COL_LENGTH(N'dbo.Report', N'request_id') IS NULL
    ALTER TABLE dbo.Report ADD request_id uniqueidentifier NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.Report') AND name = N'UX_Report_Request')
    CREATE UNIQUE INDEX UX_Report_Request ON dbo.Report(requester_user_id, request_id)
        WHERE request_id IS NOT NULL;
GO
