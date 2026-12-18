#!/usr/bin/env bash
# Give each write-test suite a separate fresh database. Existing names are refused.
set -euo pipefail
cd "$(dirname "$0")/.."
test_prefix="${1:-MizanFinal}"
if [[ ! "$test_prefix" =~ ^[A-Za-z][A-Za-z0-9_]{0,80}$ ]]; then
    echo 'Use a short database prefix containing only letters, digits and underscores.' >&2
    exit 2
fi
create_script="$(mktemp)"
trap 'rm -f "$create_script"' EXIT
for suite in constraints investor staff integration automation; do
    test_database="${test_prefix}_${suite}_Test"
    cat > "$create_script" <<SQL
IF DB_ID(N'$test_database') IS NOT NULL THROW 51102, 'Test database already exists. Choose a new test prefix.', 1;
CREATE DATABASE [$test_database];
GO
SQL
    ./scripts/sql.sh master "$create_script"
    ./scripts/sql.sh "$test_database" database/schema.sql
    ./scripts/sql.sh "$test_database" database/seed.sql
    ./scripts/sql.sh "$test_database" database/queries.sql
    ./scripts/sql.sh "$test_database" "database/tests/$suite.sql"
    ./scripts/sql.sh "$test_database" database/verify.sql
done
