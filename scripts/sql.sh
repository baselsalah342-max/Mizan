#!/usr/bin/env bash
# Execute a script inside the existing local SQL Server development container.
set -euo pipefail
if [[ $# != 2 || ! "$1" =~ ^[A-Za-z][A-Za-z0-9_]*$ ]]; then
    echo 'Usage: ./scripts/sql.sh DatabaseName path/to/script.sql' >&2
    exit 2
fi
database_name="$1"
script_path="$2"
docker exec -i "${MIZAN_SQL_CONTAINER:-sqlserver}" sh -c '
    export SQLCMDPASSWORD="$MSSQL_SA_PASSWORD"
    exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -I -b -r1 -d "$1"
' sh "$database_name" < "$script_path"
