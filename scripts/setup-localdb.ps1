param(
    [string]$Server = '(localdb)\MSSQLLocalDB',
    [string]$Database = 'MizanDevelopment'
)

$ErrorActionPreference = 'Stop'
if ($Database -notmatch '^[A-Za-z][A-Za-z0-9_]{0,79}$' -or
    $Database -in @('master', 'model', 'msdb', 'tempdb')) {
    throw 'Choose a new database name using letters, digits and underscores.'
}

$sqlcmd = (Get-Command sqlcmd -CommandType Application).Source
$connection = @('-S', $Server, '-E', '-C', '-I', '-b', '-l', '15')
$create = @"
IF DB_ID(N'$Database') IS NOT NULL
    THROW 51101, 'Database already exists. Choose a new database name.', 1;
CREATE DATABASE [$Database];
"@

& $sqlcmd @connection -d master -Q $create
if ($LASTEXITCODE -ne 0) { throw "Could not create $Database." }

$databaseDirectory = Join-Path $PSScriptRoot '../database'
foreach ($file in @('schema.sql', 'portfolio-requests.sql', 'report-requests.sql', 'alert-retention.sql', 'seed.sql', 'queries.sql', 'verify.sql', 'tests/reads.sql', 'accounts.sql', 'staff-workbench.sql')) {
    & $sqlcmd @connection -d $Database -i (Join-Path $databaseDirectory $file)
    if ($LASTEXITCODE -ne 0) { throw "$file failed in $Database. Choose a new name for a clean retry." }
}
Write-Host "Installed and verified $Database."
