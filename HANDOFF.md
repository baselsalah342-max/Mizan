# Mizan Phase 2 handoff

Last updated 18 December 2026. This is the current engineering handoff for work completed in this chat. Start here when resuming Mizan. The [README](README.md) is the shorter run guide. The Phase 1 handoffs describe the earlier demo baseline.

## Current checkpoint

| Item | Current state |
| --- | --- |
| Active checkout | `Mizan-github`, inside the original `Mizan-main` folder. Run commands from the clone. |
| Git | `main` tracks `origin/main` at `872ccd0`, `style: standardize shared action buttons`. The origin is [baselsalah342-max/Mizan](https://github.com/baselsalah342-max/Mizan). |
| Local work | Phase 2 source changes include modified, deleted, and untracked files. Nothing was staged or pushed. No Phase 2 commit was made because Git author name and email are unset. The remote commit predates this work. |
| Application | ASP.NET Core Razor Pages targeting `net10.0`. SQL Server access uses `Microsoft.Data.SqlClient` 6.1.8 and parameterized stored procedures. |
| Database | SQL Server 2025 LocalDB, instance `(localdb)\MSSQLLocalDB`, database `MizanDevelopment`. The portfolio, report, account, staff, and alert retention changes were applied to this working database. |
| Latest verification | Build passed with zero warnings and zero errors. **214 Production-mode HTTPS checks passed**, along with the SQL Investor, staff, integration, and automation suites. A separate startup test verified automatic alert archiving. |
| Deliberately deferred | Live market-data sourcing and Wallet funding. Both need a later decision from the user. |
| Submission status | The working project exists locally. The up-to-date source ZIP, final database backup, consolidated report, and final demo video were not located in this checkout. |

The outer `Mizan-main` folder originally held project files without Git metadata. During setup, we found the Git clone in `Mizan-main/Mizan-github` and verified its remote and tracking branch. The outer [project reference](../Mizan-project-reference.md) records the initial audit before backend integration. Its descriptions of demo behavior are historical. The [frontend handoff](docs/frontend-handoff.md), [database handoff](docs/backend-handoff.md), and [design decisions](docs/design-decisions.md) record the baseline and reconciliation decisions.

## How Mizan works now

1. An Administrator provisions Analyst and Admin accounts, manages companies and sectors, lists stocks, and records quotes. Investors can create their own accounts.
2. A Sharia Analyst manages versioned statements, complete activity breakdowns, rules, and standards. Saving or correcting the latest statement triggers screening with available stored inputs. Manual screening and human rulings remain available.
3. SQL Server stores each screening result and its exact statement, quote, rule evaluations, and activity snapshot. A status change for a held stock generates an alert for the affected investor. A ruling on an older result preserves the current stock status.
4. An Investor browses stored stock data, records Buy/Sell activity in their own portfolios, manages their alerts, and creates scoped reports. The app records trades the user has made.
5. The Administrator reviews standards and recent rulings from a read-only workspace and can download a managerial CSV.

Razor pages render the screens. PageModels bind and validate requests, obtain the actor ID from the signed-in identity, and coordinate work through the data classes in `Data/`. SQL procedures apply a second authorization boundary and keep related writes consistent. Workspace authorization covers GET and POST requests. Shared navigation reflects the authenticated role.

## What changed during this chat

### 1. Repository setup and baseline audit

We located and verified the GitHub clone, read [AGENTS.md](AGENTS.md), audited the source and SQL, and reviewed the supplied **CSAI 202 Project Requirements Fall 2025** PDF. The course separates the Phase 1 screens and SQL submission from the Phase 2 integrated application. The existing Razor app and SQL schema already provided a foundation, so the work connected them in place.

At that point, the web app rendered fixture-backed role previews. SQL Server already had a separate 21-table schema, reproducible seed data, procedures, tests, and a documented Phase 1 backup. The ignored original design PDF, Figma and ERD files were unavailable in this clone. The audit used the recorded screen map and design decisions.

### 2. SQL-backed stock screener and details

Connected the existing stock screens to `StockScreener` and `StockDetails`. The list uses SQL for ticker/company search, sector/status/standard filters, quote changes, rule counts, and pagination. Detail pages show saved quotes, statement and standard versions, rule results, business activities, and rulings. `StockDetails` gained an optional ticker argument while retaining existing stock-ID calls.

This was the first integrated slice because it proved Razor-to-SQL reads against real procedures before private writes were wired. The developer seed quotes remain fictional, and manually entered quotes come from the same SQL tables. The old stock chart and fixture paths remain as preview code. The connected stock pages use stored data when the database is configured.

**Files** [Mizan.csproj](Mizan.csproj), [Data/StockCatalog.cs](Data/StockCatalog.cs), [Pages/Stocks/](Pages/Stocks/), [database/fragments/investor.sql](database/fragments/investor.sql), and [scripts/setup-localdb.ps1](scripts/setup-localdb.ps1).

### 3. Accounts, sign-in, and role permissions

Replaced the development role selector with SQL-backed registration, sign-in, sign-out, password changes, and Admin user management. Public registration writes only Investors. An Administrator can provision additional Admins, Analysts, and Investors, edit accounts, or suspend them. The first Administrator is created using a one-time terminal bootstrap. Seeded users have unusable password placeholders.

The app uses ASP.NET Core’s password hasher and an authentication cookie. It rechecks the account status, role, and a fingerprint of the password hash against SQL Server on authenticated requests. Role and credential changes invalidate stale sessions. Login uses a generic failure message. Account forms are rate-limited, and POST forms use antiforgery protection. SQL Server also verifies the actor on protected procedures.

The existing `User` table was sufficient, so there was no new identity schema. User ownership could now be enforced with the real authenticated user ID.

**Files** [Program.cs](Program.cs), [Accounts/AccountAccess.cs](Accounts/AccountAccess.cs), [Accounts/AdminBootstrap.cs](Accounts/AdminBootstrap.cs), [Data/AccountStore.cs](Data/AccountStore.cs), [database/accounts.sql](database/accounts.sql), [Pages/Account/](Pages/Account/), [Pages/Admin/Users.cshtml.cs](Pages/Admin/Users.cshtml.cs), and [Pages/Shared/_Layout.cshtml](Pages/Shared/_Layout.cshtml). The old `Demo/DevelopmentPreviewFilter.cs` was removed.

### 4. Investor dashboard, portfolios, and Buy/Sell records

Connected the dashboard and portfolio pages to the signed-in Investor’s SQL data. New accounts start with an empty portfolio list. Investors can create a named portfolio, view holdings and history, and record a buy or sell. The screens use recorded quotes for valuations and identify unpriced positions.

`InvestorRecordTransaction` locks the owned portfolio, validates the stock and trade inputs, and stores the trade and holding update in one database transaction. A buy recalculates weighted-average cost. A partial sell preserves cost per share, and a full sale closes the holding while retaining history. SQL rejects overselling, future dates, and purchases of Non-compliant stocks. Investors may sell Non-compliant holdings they already own. A saved request key makes a retried trade idempotent. Ownership failures return 404.

These rules belong in SQL so a direct POST, concurrent submission, or retry cannot bypass the checks shown in the browser.

**Files** [Data/PortfolioStore.cs](Data/PortfolioStore.cs), [Pages/Investor/Index.cshtml.cs](Pages/Investor/Index.cshtml.cs), [Pages/Investor/Index.cshtml](Pages/Investor/Index.cshtml), [Pages/Portfolios/](Pages/Portfolios/), [database/portfolio-requests.sql](database/portfolio-requests.sql), and [database/fragments/investor.sql](database/fragments/investor.sql). The old portfolio and dashboard fixture classes were removed.

### 5. Investor alerts and reports

Connected the Alerts list and actions to SQL-owned records. Both the recipient and portfolio owner are checked. Investors can mark an alert handled or dismiss it. Repeating a completed action preserves its original timestamp. The automated retention changes are described below.

Reports persist one scope and target, a report type, and content options. Scope is exactly one owned portfolio, stock, or company. The saved report view and download check report ownership and portfolio ownership. The authenticated report page renders a self-contained HTML download. The Analyst’s stored rule evaluations and activities are included when requested. SQL saves the report selection, and opening or downloading it uses current scoped data. The document shows both when the selection was created and when its data was read. A request key prevents duplicate report selections on retry.

This keeps the approved report scope and makes reporting usable without a separate PDF library or document store. Users can print the HTML to PDF if needed.

**Files** [Data/InvestorAlertStore.cs](Data/InvestorAlertStore.cs), [Data/InvestorReportStore.cs](Data/InvestorReportStore.cs), [Pages/Alerts/](Pages/Alerts/), [Pages/Reports/](Pages/Reports/), [wwwroot/js/reports.js](wwwroot/js/reports.js), [database/report-requests.sql](database/report-requests.sql), and [database/fragments/investor.sql](database/fragments/investor.sql). The old alert and report fixtures were removed from the connected flows.

### 6. Scholar workflow, Admin reference data, and managerial reporting

Connected the Analyst’s review queue, manual screening, result and ruling pages, versioned statements, activity snapshots, and standard/rule management. A correction creates a new statement version and archives the superseded version for the same period. An activity save writes a whole breakdown totaling exactly 100% so screening can reuse a consistent dated snapshot. Standards can be drafted, populated with rules, and published. Publishing makes the selected version active and deactivates the other versions of that standard name. Used rules and historical results retain their interpretation. Ruling and activity saves check the version read by the form to protect against stale edits.

Admin forms now persist sector and company creation, sector merges, stock listings, and quotes. Admin Standards and Rules shows saved standards and rulings with read-only oversight. Admin Analytics uses database counts and produces the managerial CSV. Quote freshness on that dashboard means the latest quote is missing or older than seven days.

These changes reused the tested SQL staff procedures and kept Admin and Analyst permission boundaries separate. The shared staff layer reads and writes parameterized procedures with the authenticated actor ID. Admin-entered quotes can support a classroom demonstration while the live feed decision is open.

**Files** [Data/StaffStore.cs](Data/StaffStore.cs), [Data/StandardsView.cs](Data/StandardsView.cs), [Pages/StaffPageModel.cs](Pages/StaffPageModel.cs), [Pages/Analyst/](Pages/Analyst/), [Pages/Admin/](Pages/Admin/), [Pages/Shared/_StaffFeedback.cshtml](Pages/Shared/_StaffFeedback.cshtml), [Pages/Shared/_StandardData.cshtml](Pages/Shared/_StandardData.cshtml), [wwwroot/js/activities.js](wwwroot/js/activities.js), [database/fragments/staff.sql](database/fragments/staff.sql), and [database/staff-workbench.sql](database/staff-workbench.sql). Superseded staff fixture classes were removed.

### 7. Automatic re-screening and 30-day alert archiving

Automatic screening was added to `ScholarAddStatement`. Saving or correcting the **latest financial period** evaluates eligible listings in the same database transaction as the statement and metrics. Both manual and automatic screening reuse `EvaluateStockListing`. A listing keeps its prior active standard when it has recorded company activities for that standard. Otherwise the app selects the newest eligible active standard by ID. The evaluator uses supplied metrics, the latest recorded quote, active rules, and the current complete activity snapshot.

If inputs are missing, the statement is saved and the affected listings are reported as skipped. Earlier historical periods are saved without superseding the company’s current screening. Automatic results are stored as `AUTO` and retain their source statement. A resulting status change raises an alert for investors holding the stock. This avoids inventing market-cap measurements or overriding current screening with older-period data.

Alert dismissal now stamps `dismissed_at` separately from `archived_at`. Open alerts can become Handled or Dismissed. Dismissed alerts remain in that tab for 30 days and then move to Archived. `AlertArchiveService` checks at startup and hourly while running. Opening Alerts also catches up due alerts for that investor. The SQL procedure is safe to repeat. The migration preserves old archive dates and gives legacy unarchived dismissals with no known timestamp a full 30-day period from migration.

**Files** [database/fragments/staff.sql](database/fragments/staff.sql), [database/fragments/investor.sql](database/fragments/investor.sql), [database/schema.sql](database/schema.sql), [database/alert-retention.sql](database/alert-retention.sql), [Data/AlertArchiveService.cs](Data/AlertArchiveService.cs), [Data/InvestorAlertStore.cs](Data/InvestorAlertStore.cs), [Pages/Alerts/](Pages/Alerts/), [Pages/Analyst/Statements/Add.cshtml.cs](Pages/Analyst/Statements/Add.cshtml.cs), [Pages/Analyst/Result.cshtml](Pages/Analyst/Result.cshtml), [database/tests/automation.sql](database/tests/automation.sql), and [docs/design-decisions.md](docs/design-decisions.md).

## Database and tooling map

| File or directory | Purpose |
| --- | --- |
| [database/schema.sql](database/schema.sql) | The 21-table schema, constraints, and indexes. Includes the current request keys and alert retention columns. |
| [database/seed.sql](database/seed.sql) | Reproducible fictional data used for the course and regression suites. The stock and financial examples can be replaced with approved inputs later. |
| [database/fragments/](database/fragments/) and [database/queries.sql](database/queries.sql) | Investor and staff procedure source fragments and the combined install script. Keep both together when changing procedures. The current combined script defines 38 procedures and the activity snapshot type. |
| [database/accounts.sql](database/accounts.sql) and [database/staff-workbench.sql](database/staff-workbench.sql) | Six account procedures and three staff workbench procedures, installed after the core queries. |
| [database/portfolio-requests.sql](database/portfolio-requests.sql), [database/report-requests.sql](database/report-requests.sql), and [database/alert-retention.sql](database/alert-retention.sql) | Idempotent upgrade scripts for an existing Phase 2 database. Install them before updating `queries.sql`. |
| [scripts/setup-localdb.ps1](scripts/setup-localdb.ps1) | Creates a fresh database, applies scripts in order, seeds it, and runs baseline checks. Refuses to overwrite an existing database. |
| [database/verify.sql](database/verify.sql) and [database/tests/](database/tests/) | SQL data integrity checks, ownership and write regressions, cross-role scenarios, and automation boundary tests. |
| [scripts/auth-smoke.py](scripts/auth-smoke.py) | Current HTTP integration suite. It creates disposable accounts and exercises ownership, permissions, real writes, reports, and alerts. |
| [scripts/sql.sh](scripts/sql.sh) and [scripts/test-database.sh](scripts/test-database.sh) | Bash helpers for a configured SQL Server container. The test runner uses fresh databases for constraints, Investor, staff, integration, and automation suites. |
| [database/backup.sql](database/backup.sql) and [database/restore-test.sql](database/restore-test.sql) | Historical SQL Server container backup and restore scripts. Adapt the database name and file paths for the final LocalDB or lab backup. Use a fresh restore target. |

## Run and verify

From PowerShell inside `Mizan-github`, use the existing upgraded database:

~~~powershell
$env:ConnectionStrings__Mizan = 'Server=(localdb)\MSSQLLocalDB;Database=MizanDevelopment;Integrated Security=true;Encrypt=true;TrustServerCertificate=true'
$env:ASPNETCORE_ENVIRONMENT = 'Development'
dotnet run --no-launch-profile --urls http://localhost:5100
~~~

If the database has no credentialed Admin, run `dotnet run --no-launch-profile -- --bootstrap-admin` once after configuring the connection and before starting the web app. Choose a fresh email and enter a password at the prompt. The example connection uses Windows integrated authentication for LocalDB. Keep deployment connection secrets outside the repository.

For a fresh verification run, choose an unused disposable database name and use the integrated suite:

~~~powershell
./scripts/setup-localdb.ps1 -Database MizanAuthVerificationHandoff
$env:ConnectionStrings__Mizan = 'Server=(localdb)\MSSQLLocalDB;Database=MizanAuthVerificationHandoff;Integrated Security=true;Encrypt=true;TrustServerCertificate=true'
dotnet build --nologo
python scripts/auth-smoke.py --production --localdb-alerts
~~~

The Production-mode test needs an ASP.NET localhost development certificate. Use an accessible Python installation. The test seeds its own accounts and writes test data, so keep it separate from the working and submission databases. Older `scripts/smoke.py` and `scripts/browser-smoke.cjs` describe the unauthenticated Phase 1 preview.

On this Windows machine, an early restricted test process crashed when the default logger tried to write to the Windows Event Log. If the same permission error occurs, use `$env:Logging__EventLog__LogLevel__Default = 'None'` for that PowerShell session. Stop any older Mizan instance before building in the default output folder. Verification used a separate ignored `bin/` output when a running instance locked the normal executable.

### Recorded verification

| Checkpoint | Evidence |
| --- | --- |
| Initial audit | Build, 429 Development HTTP requests, and 92 Production access checks passed against the old preview architecture. These counts describe the baseline. |
| Stock integration | SQL installed on LocalDB. Sixteen SQL-backed HTTP checks and the earlier preview regression suites passed. |
| Authentication | 70 Production HTTPS checks passed, including role isolation, direct POST rejection, and invalidation of stale sessions. |
| Portfolios | 114 HTTPS checks and the SQL Investor/cross-role suites passed, including cross-owner denial and simultaneous trade retries. |
| Alerts and reports | 157 HTTPS checks passed, including owned alert actions, all report scopes, HTML download authorization, and retry behavior. |
| Staff integration | 208 HTTPS checks and the SQL staff and cross-role suites passed. The tested flow includes an Analyst decision reaching the Investor’s alert list and Admin data reaching Investor screens. |
| Latest automation | 214 Production HTTPS checks passed. SQL tests verified automatic saves and corrections, multiple listings, missing inputs, historical-period protection, snapshot links, alert creation, the 30-day boundary, and scoped archive catch-up. A standalone startup check archived a due alert without an investor request. |
| Working database upgrade | Verified `MizanDevelopment` after upgrade. Existing counts stayed at 45 statements, 80 results, and 42 alerts. The retention migration stamped 13 legacy dismissed rows without known dismissal times. The integrity script passed. |

These are local verification results. Final user acceptance, the lab’s SQL Server restore compatibility, and an independent clean-machine run of the final submission are still open.

## What remains and where to pick up

### Deferred functionality

| Decision | Current baseline | Start here when resumed |
| --- | --- | --- |
| **Live market data and screening inputs** | Admin enters listings and quotes manually. Stock pages read SQL records. Screening evaluates supplied metrics against active rules. There is no external market-data feed or automatic market-cap calculation. | Agree on the exchange/provider and approved source for listings, quotes, shares outstanding or market capitalization. Review `Data/StockCatalog.cs`, `Pages/Admin/Stocks*`, `Price_Quote`, and the statement metric procedures before choosing an import or integration design. Keep source credentials server-side. |
| **Wallet funding** | Wallet, Add Funds, receipt, status, and history are labeled previews. `Demo/FundingDemoStore.cs` holds session-scoped process-memory state. There is no durable ledger, receipt upload, real deposit verification, or payment integration. | Choose a verified bank-transfer workflow or a payment provider. Start from `Pages/Investor/Wallet*`, `Pages/Investor/Funding*`, `Pages/Investor/UploadReceipt*`, and `Demo/FundingDemoStore.cs`. A future implementation needs account-owned persisted records and trusted confirmation before a balance changes. |

The user explicitly deferred both decisions. The agreed automatic screening and alert retention work is complete with the stored-data and historical-period behavior above. The classroom flow can use prepared SQL data and manual Admin input.

### Submission and final acceptance

1. **Capture the current source.** Configure the actual Git author name/email, review the working tree and index, and make the local commit using the project’s workflow. Until then, package the working-tree source itself, including the new untracked C# files and SQL scripts. Exclude `bin/`, `obj/`, IDE caches, and secrets.
2. **Prepare and test a fresh final database backup.** The Phase 1 backup is documented in [docs/backend-handoff.md](docs/backend-handoff.md), and the file was not present in this checkout. Build a current submission database from the shipped scripts or upgrade a suitable clean database. Verify it, create a backup, and restore it under a distinct name. Confirm the lab SQL Server version before packaging a SQL Server 2025 backup.
3. **Perform the final clean-machine and manual browser walkthrough.** Verify installation from the submitted files, first Admin bootstrap, separate role access, responsive layouts and keyboard navigation, report view/download, and the portfolio ownership rejection. The newest automated verification is HTTP and SQL based. The earlier Chromium checks refer to Phase 1 screens.
4. **Prepare the course deliverables.** The course PDF calls for a project ZIP with creation/sample-data scripts, the database backup, a working demo video of at most five minutes, and a single consolidated report covering analysis, design, implementation, and team workload. Include the final ERD/schema, current screen captures and functionality, and actual contributions from teammates. Earlier handoffs can supply technical history. The team still needs to confirm the submission names, team details, and packaging.

### Suggested demo path

1. Sign in as Admin. Open user management and Analytics. Add or select a company listing and record a quote.
2. Sign in as an Investor and record a Buy for an eligible listing in an owned portfolio. Use a second Investor to demonstrate that the same portfolio URL is private.
3. Sign in as an Analyst. Save or correct the latest statement with the required metrics under an applicable active standard. Show the automatic result and save a justified ruling if needed to demonstrate a status change.
4. Return to the Investor account. Open the alert caused by the status change, show its saved state, and download a portfolio report. Open the Admin managerial CSV as the final reporting example.

## Read next

- [AGENTS.md](AGENTS.md) defines task boundaries, verification, and local Git rules.
- [README.md](README.md) contains current setup and feature instructions.
- [docs/design-decisions.md](docs/design-decisions.md) records design discrepancies and the final screening and retention behavior.
- [docs/schema-decisions.md](docs/schema-decisions.md) and [docs/seed-cases.md](docs/seed-cases.md) explain the Phase 1 data model and seed scenarios. Use current SQL when an older document differs.
- The original course reference is `CSAI 202 Project Requirements Fall 2025.docx (1).pdf`. It was supplied in Downloads and is outside Git.
