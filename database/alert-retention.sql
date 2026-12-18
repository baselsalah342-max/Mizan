-- Upgrade existing databases before installing the updated procedures.
SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF COL_LENGTH(N'dbo.Alert', N'dismissed_at') IS NULL
    ALTER TABLE dbo.Alert ADD dismissed_at datetime2(0) NULL;

-- Previously archived rows used their archive time as their dismissal time.
-- Older unarchived rows have no recorded dismissal time, so give them a full retention period.
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE parent_object_id = OBJECT_ID(N'dbo.Alert') AND name = N'CK_Alert_Dismissed_Date')
BEGIN
    EXEC(N'UPDATE dbo.Alert SET dismissed_at = COALESCE(archived_at, CASE WHEN created_at > SYSUTCDATETIME() THEN created_at ELSE SYSUTCDATETIME() END)
           WHERE state = ''dismissed'' AND dismissed_at IS NULL;');
    EXEC(N'ALTER TABLE dbo.Alert WITH CHECK ADD CONSTRAINT CK_Alert_Dismissed_Date CHECK (
          (state = ''dismissed'' AND dismissed_at IS NOT NULL AND dismissed_at >= created_at
              AND (archived_at IS NULL OR archived_at >= dismissed_at))
          OR (state <> ''dismissed'' AND dismissed_at IS NULL AND archived_at IS NULL));');
END;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.Alert') AND name = N'IX_Alert_ArchiveDue')
    EXEC(N'CREATE INDEX IX_Alert_ArchiveDue ON dbo.Alert(state, archived_at, dismissed_at);');
COMMIT;
GO
