-- Server-side path inside the existing SQL Server container.
-- Run after read-only verify.sql passes on the pristine seed dataset.
USE master;
GO
BACKUP DATABASE Mizan
TO DISK=N'/var/opt/mssql/backup/Mizan.bak'
WITH COPY_ONLY, INIT, CHECKSUM, COMPRESSION, STATS=10;
GO
RESTORE VERIFYONLY FROM DISK=N'/var/opt/mssql/backup/Mizan.bak' WITH CHECKSUM;
GO
