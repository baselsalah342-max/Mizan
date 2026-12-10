# DB-00A — SQL Server environment

The existing local Docker container `sqlserver` was reused. No new server, password, host port, or volume was created. Existing non-Mizan databases were left intact.

| Item | Observed value |
| --- | --- |
| Engine | Microsoft SQL Server 2025 RTM-CU11, KB5129223 |
| Build | `17.0.5065.9` (X64), 4 Nov 2026 |
| Edition | Enterprise Developer Edition (64-bit) |
| Container image | `mcr.microsoft.com/mssql/server:2025-latest` |
| Container OS | Ubuntu 24.04.5 LTS |
| Docker engine | `29.10.1` |
| Host endpoint | `localhost,1433` |
| SQL command utility | `/opt/mssql-tools18/bin/sqlcmd` inside the container |
| Persistent data | Docker volume `sqlserver-data`, mounted at `/var/opt/mssql` |
| Server backup directory | `/var/opt/mssql/backup` (created and write access checked) |
| Lab engine version | Not supplied; compatibility with the lab remains unverified |

## Connection and script execution

The commands use the existing container's `MSSQL_SA_PASSWORD` environment variable without displaying it or writing a connection string. `-C` trusts this local development server's certificate. `-b` makes SQL errors return a failing process status. The `sa` login is used for isolated development setup and verification; this is not an application authentication design.

Run from the repository root. Keep the single quotes around the shell command so password expansion occurs inside the container:

```bash
docker ps --format '{{.Names}} {{.Image}} {{.Ports}}'
docker exec sqlserver sh -c 'export SQLCMDPASSWORD="$MSSQL_SA_PASSWORD"; exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -Q "SELECT @@VERSION AS EngineVersion;"'

# After creating the empty database, execute files against that database:
docker exec -i sqlserver sh -c 'export SQLCMDPASSWORD="$MSSQL_SA_PASSWORD"; exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -d Mizan' < database/schema.sql
docker exec -i sqlserver sh -c 'export SQLCMDPASSWORD="$MSSQL_SA_PASSWORD"; exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -d Mizan' < database/seed.sql
docker exec -i sqlserver sh -c 'export SQLCMDPASSWORD="$MSSQL_SA_PASSWORD"; exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -d Mizan' < database/queries.sql
docker exec -i sqlserver sh -c 'export SQLCMDPASSWORD="$MSSQL_SA_PASSWORD"; exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -d Mizan' < database/verify.sql
```

The file commands document the agreed execution mechanism; their schema, seed, query and verification results belong to DB-00B through DB-04. DB-00A itself tested the connection and database creation below.

For an external SQL client, use SQL authentication against `localhost,1433` with the user's existing locally held credentials. No credentials have been added to Git. This environment did not require copying the password into another file.

## Actual DB-00A checks

Connection as `sa` and `SELECT @@VERSION` succeeded. There was no existing `Mizan` database at inventory time. A scratch database named `MizanEnvironmentCheck` was created only after checking that name was unused. Within it, `dbo.ConnectionCheck (Id int NOT NULL PRIMARY KEY)` was created, row `1` inserted, and `COUNT(*)` returned **1**. The connection switched to `master`, and the scratch database was dropped successfully. The script was executed with:

```bash
docker exec -i sqlserver sh -c 'export SQLCMDPASSWORD="$MSSQL_SA_PASSWORD"; exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -d master' < /tmp/mizan-environment-check.sql
docker exec sqlserver mkdir -p /var/opt/mssql/backup
docker exec sqlserver sh -c 'test -w /var/opt/mssql/backup && echo "Backup directory writable"'
```

An initial scratch-check command contained an incorrectly escaped SQL quote and failed parsing before creating any object; the corrected SQL file above then passed. No failed database action was treated as successful.

DB-00A did not run the Mizan schema, seed, final backup, or restore. Those are dependency-gated checks owned by the lead. Backup and restore must use SQL Server paths; `docker cp` copies the finished backup between the container and the submission directory. See Microsoft's [container restore guide](https://learn.microsoft.com/en-us/sql/linux/tutorial-restore-backup-in-sql-server-container?view=sql-server-ver17).

## Version limit

A backup produced on SQL Server 2025 cannot be restored to an older SQL Server engine, even if the database compatibility level is lowered. The lab version was not supplied. Deliver the reproducibility SQL alongside the backup; use those scripts on an older compatible lab engine if required, then produce and test a backup there. See Microsoft's [restore and recovery overview](https://learn.microsoft.com/en-us/sql/relational-databases/backup-restore/restore-and-recovery-overview-sql-server).

Discussion point: `docker exec -i` streams the SQL file to the command utility, while the database files and backup stay in the SQL Server volume. The Razor Pages demo remains independent of this connection.
