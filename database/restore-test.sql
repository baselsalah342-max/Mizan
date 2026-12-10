-- Requires the backup at this SQL Server-side path and an UNUSED target name.
-- The delivered backup was made on SQL Server 2025; older engines cannot restore it.
USE master;
GO
IF DB_ID(N'MizanRestoreTest') IS NOT NULL
    THROW 51100, 'MizanRestoreTest already exists. Choose a new restore name and file paths.', 1;
GO
RESTORE FILELISTONLY FROM DISK=N'/var/opt/mssql/backup/Mizan.bak';
RESTORE DATABASE MizanRestoreTest
FROM DISK=N'/var/opt/mssql/backup/Mizan.bak'
WITH MOVE N'Mizan' TO N'/var/opt/mssql/data/MizanRestoreTest.mdf',
     MOVE N'Mizan_log' TO N'/var/opt/mssql/data/MizanRestoreTest_log.ldf',
     CHECKSUM, RECOVERY, STATS=10;
GO
