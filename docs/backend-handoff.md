# Mizan Phase 1 database handoff

## Scope and source record

The Phase 1 SQL deliverables support the completed Razor Pages demo; the app continues to use fictional in-memory fixtures. No PageModel is connected to SQL Server, no real account is created, and no authentication or report file generation is implemented in this run. Run the frontend with `./scripts/run-demo.sh` at http://localhost:5100. Its project targets `net10.0`; see [frontend handoff](frontend-handoff.md) for the previously completed checks and manual acceptance.

The schema source is the newest logical diagram found in the project tree: `../er-dr/phase4/sharia_logical_erd.drawio`, modified 25 Nov 2026. The expected `.design/sharia_logical_erd.drawio` did not exist initially; the source was copied there for local review. SHA-256: `c7fc7b26a3ccb353770daa8afe0e29881b8c3ba46bf44e6e6ff7f7bef8db06a5`. Its Logical ERD and Relationship index pages describe 21 modeled tables. The matching Phase 4 conceptual diagram supports the relationship interpretation. Both copied sources remain local under ignored `.design/`.

The screen reference is `.design/UI_UX.pdf`: pages 1–5 are foundations and pages 6–27 contain 22 application states on 21 routes. The inventory below was checked against the PDF text, frontend handoff, PageModels and fixtures. It identifies required SQL behavior; final executable query names, counts and database verification belong to the integration results.

## Recorded differences and decisions

- The user explicitly assigned Phase 1 database work, extending the frontend-only scope in `AGENTS.md`. SQL integration into Razor Pages and real authentication remain separate tasks.
- The diagram names the scholar role Sharia Analyst; the UI displays Sharia analyst, and displays Administrator for Admin. These labels refer to the same two staff roles. Role checks in SQL must use the schema's exact stored values.
- The PDF has inconsistent CLOG status and portfolio totals. Existing frontend decisions in [design decisions](design-decisions.md) already centralize CLOG as Non-compliant and compute portfolio totals. Seed data must be internally coherent; it need not reproduce contradictory PDF numbers or the frontend's abbreviated transaction history.
- The ERD explicitly requires blocking new non-compliant additions. The existing transaction demo only checks known stocks, dates, quantity, price and overselling. The Phase 1 SQL write policy rejects every BUY when `Stock.current_status = 'Non-compliant'`, including increasing an existing position. SELL remains allowed, and Under review BUY is allowed. Existing downgraded holdings remain visible. This backend rule does not change the completed demo.
- Market-cap ratios cannot be calculated from the modeled fields alone: the ERD has price quotes but no shares-outstanding/market-cap denominator. Screening ratio metrics are supplied fictional measurements, labeled as such. Do not claim that a quote alone produces a real market cap or that Phase 1 performs live financial screening.
- The add-statement PDF promises automatic screening of every listing for the company. The schema can preserve statement, metric and result history; any implemented screening write must explicitly document how supplied ratio metrics produce those results. A successful statement insert alone must not be described as completed screening.
- The PDF says dismissed alerts are archived after 30 days. The ERD has `archived_at` but no separate dismissal timestamp or scheduled-job entity. The inventory requires dismiss and archive semantics to be stated by the implemented SQL; no background scheduler is implied by storing a timestamp.
- A report has exactly one portfolio, stock or company scope. `report_type` is independent of scope. `filter_parameters` stores requested inclusion options, not extra target IDs that bypass ownership checks. Report rows represent metadata; there is no modeled file/blob storage.

## Screen and query inventory (DB-00C)

All query inputs below are SQL parameters. Investor user IDs must eventually come from the server's authenticated identity; accepting an arbitrary actor ID is not production authentication. Until that task is assigned, the app's workspace gate remains an explicitly development-only preview. Staff writes require the correct active role; Admin's standards/rulings screen is read-only.

| PDF / screen / route | Reads needed | Form/action SQL and boundary |
| --- | --- | --- |
| 6 · Sign in · `/Account/Login` | Future account lookup by normalized email and status. | Password hashing/verification, login sessions and authentication are deferred. The current form only validates a demo submission; seed hashes must be unusable placeholders. |
| 7 · Create account · `/Account/Register` | Future duplicate-email check. | Future account creation fixes role to Investor, validates full name/email and optional investor-only risk. Do not accept a public staff role; password handling and real registration are deferred. |
| 8 · Welcome · `/` | No required personalized SQL; optional fictional example stock/result for public illustration. | Navigation only. No write. |
| 9 · Investor dashboard · `/Investor` | Own portfolios; positive holdings valued at latest quotes; value by compliance state and compliant percentage; open-alert counts; attention holdings; recent transactions; active standard; pending rulings related to own stocks. | New portfolio and Open alerts navigate to their respective flows. Every portfolio/holding/transaction/alert projection is scoped to the investor. |
| 10 · Stock details · `/Stocks/Details?ticker=NDFD` | Stock/company/sector, latest quote, selected/latest screening result and standard, statement version, rule measurements/limits/pass flags, exact activity versions linked to that result, relevant ruling/justification. | Add to portfolio navigates with selected stock; Download report uses the report flow. No stock mutation by Investor. |
| 11 · Portfolios · `/Portfolios` | Own portfolios with creation date, positive holding count, latest market value and compliant share by value, including empty portfolios. | Create named portfolio for active Investor; validate name and uniqueness within that owner's portfolios. Other owners' IDs must not be accessible. |
| 12 · Portfolio details · `/Portfolios/Details?id=1` | Owned portfolio; holdings with quantity, average cost, latest price, value/status; transaction history ordered by date/ID; totals. | Generate report targets this owned portfolio. Add transaction opens the next state. Check ownership before returning any detail. |
| 13 · Add transaction · `/Portfolios/Details?id=1&add=true` | Owned portfolio, selectable stock and quote/status, matching holding and available quantity. | Atomic BUY/SELL plus cached holding update. Validate positive quantity/price, known stock, date within allowed portfolio/history bounds, ownership and no overselling. Reject Non-compliant BUY; allow SELL. Maintain weighted average cost; close zero-quantity holdings while preserving transactions. Cancel writes nothing. |
| 14 · Alerts · `/Alerts` | Investor's alerts by open/handled/dismissed state, counts, stock/portfolio, prior/new status, result and raised date. | Only own open alerts may become handled or dismissed. Preserve history and timestamps; define archive timing separately. Investor cannot edit result/ruling through an alert. |
| 15 · Reports · `/Reports` | Own previous report metadata; owned portfolio choices; available stock/company targets; scoped data, rules and activities for the selected target. | Insert report metadata after validating allowed type/include and exactly one valid scope. Portfolio scope must be owned. Download lookup must check requester ownership; no actual file is generated by these tables. |
| 16 · Review queue · `/Analyst/Queue` | Latest failed/review results awaiting a completed ruling; company/ticker search, failed-rule and waiting filters; measurements, thresholds, evaluation dates; pending/oldest/weekly ruling summaries and active standard. | Open result and Run manual screening navigate. Scholar workspace; no Admin mutation. |
| 17 · Stock screener · `/Stocks` | Search ticker/company; filter sector/status/standard; latest quote and previous quote for change, rules passed/total, current result/status; deterministic paging. | Apply filters only. Stock listing data is readable; no Investor write. |
| 18 · Result and ruling · `/Analyst/Result?ticker=CLOG` | Result/automated outcome, evaluations and exact standard; linked activity versions; previous rulings with scholar/date; statement and quote used. | Active scholar submits confirm automated outcome, override to Compliant, or keep Under review, with 20–2000 non-padding-character justification. Append ruling; update effective result/stock status consistently and create status-change alerts for affected portfolio owners when appropriate. Keep automated outcome intact. |
| 19 · Manual screening · `/Analyst/Manual` | Stock options, active standard, statements belonging to selected stock's company, latest suitable quote and recent manual runs with actor/outcome. | Active scholar creates a MANUAL result and evaluations/activity snapshots as one transaction. Reject mismatched statement company, quote stock, rule standard and activity company/standard. Calculations use supplied fictional ratio measurements within modeled limits. |
| 20 · Company activities · `/Analyst/Activities` | Company/standard/classification filters; activity description, revenue share, version and valid-from. | Active scholar adds an activity/classification version; validate 0–100 share and coherent company/standard version totals. Preserve old rows so historical results retain their exact linked activity versions. |
| 21 · Financial statements · `/Analyst/Statements` | Filter/select company and statement; period/version/correction parent, submitting scholar/date, current/archive state; financial metrics and units. | Select and Correct navigate; historical snapshots remain readable. No in-place metric rewrite after use. |
| 22 · Add statement · `/Analyst/Statements/Add` | Company options; current statement correction choices for same company/period; metric definitions. | Active scholar inserts statement and six raw financial metrics atomically. Validate nonnegative figures; non-compliant income ≤ revenue; liquid assets/deposits ≤ total assets; correction matches current company/period, increments version, archives prior version. New periods start at version 1. See supplied-ratio and auto-screening limit above. |
| 23 · Scholar standards · `/Analyst/Standards` | Standard versions; selected version's rules, metrics/units, comparison/threshold, active flags, creator and update time. | Active scholar creates a new inactive standard version and adds rules. Validate name/version uniqueness, metric, operator and threshold. Used standard/rule history must remain explainable; do not rewrite prior result interpretation. |
| 24 · Users · `/Admin/Users` | Search name/email and role/status filters; created date and selected edit record. | Active Admin creates/invites metadata, edits allowed profile/role, suspends users. Duplicate email and invalid role/status reject. Real invitation delivery/authentication remains deferred. Changes must preserve investor-only ownership and scholar-authored history; reject incompatible role changes rather than orphaning records. |
| 25 · Admin standards/rulings · `/Admin/Standards` | Standard versions/rules and recent rulings with company, justification, scholar and decision date. | Read-only oversight. No Admin standard, rule or ruling mutation handler/query. |
| 26 · Companies/sectors · `/Admin/Companies` | Company/sector counts and active/merged state, merger target names, listing counts. | Active Admin adds company to active sector; merges two distinct active sectors, moving company membership and preserving source row/history with merge pointer. Reference merges must reject invalid/self targets and avoid cycles. Company merge history is modeled, although the approved screen exposes only sector merging. |
| 27 · Stocks/prices · `/Admin/Stocks` | Listings with company/status, most recent quote/time; active-company choices and price history/source. | Active Admin adds unique valid ticker to active company, initially Under review with no invented quote/result. Records positive quote with supported source/date. Quote insertion preserves history and does not itself claim a completed screening. |

## Seed size agreement and reproducibility

Page 7 of the local course requirements PDF asks for data in every table and 30–40 tuples in major tables, without naming those tables. This run uses the stronger target of at least 40. Treat these 16 operational/history tables as major and target at least 40 rows in each: `User`, `Company`, `Stock`, `Price_Quote`, `Portfolio`, `Portfolio_Holding`, `Transaction`, `Alert`, `Report`, `Financial_Statement`, `Financial_Metric`, `Compliance_Result`, `Rule_Evaluation`, `Ruling`, `Company_Activity`, `Compliance_Result_Activity`.

The five domain/reference tables are `Sector`, `Business_Activity`, `Compliance_Standard`, `Metric_Definition`, and `Compliance_Rule`. Populate every table, but use believable domain counts and a small set of standard versions and rules rather than manufacturing 40 standards. All names, contact addresses, measurements and activity are fictional. Stable IDs and fixed dates make cross-screen examples and rejected-case tests reproducible. The seed must include every supported compliance/alert state, old/new statement versions, rulings, multiple portfolios and buy/sell histories consistent with cached holdings.

## Verification and final handoff ownership

DB-00C is the inventory portion of this document. The lead records the actual DB-00A through DB-04 execution results, all 21 row counts, final procedure-to-screen mapping, rejected cases, backup/restore commands, backup location/checksum, tested engine version/compatibility, frontend regression checks and integration commit hashes after those steps run. This inventory alone does not assert that SQL or backup validation passed.

For discussion, explain two boundaries: a transaction and its cached holding must change in one database transaction, and report scope is a database CHECK plus an investor ownership check. Neither a foreign key nor a browser dropdown alone proves the requesting user has permission.

## Run and reproduce

The local helper streams SQL into the existing `sqlserver` Docker container and uses its existing password environment variable without exposing it. It accepts a database name and SQL file. It does not configure an application connection string. See [environment details](sql-server-environment.md) and [schema decisions](schema-decisions.md).

On an instance where `Mizan` does not already exist:

```bash
./scripts/sql.sh master database/create.sql
./scripts/sql.sh Mizan database/schema.sql
./scripts/sql.sh Mizan database/seed.sql
./scripts/sql.sh Mizan database/queries.sql
./scripts/sql.sh Mizan database/verify.sql
```

For another SQL Server instance, use SSMS with the selected database or `sqlcmd -S SERVER -d DATABASE -b -i FILE`; keep its credentials outside Git. The SQL files have no application connection strings. The lab's SQL Server version was not supplied. This run uses SQL Server 2025 `17.0.5065.9`; its `.bak` requires SQL Server 2025 or newer. The scripts use conventional T-SQL, but execution on an older engine remains unverified.

Run the completed frontend independently:

```bash
./scripts/run-demo.sh
# In another terminal, after the app is listening:
python scripts/smoke.py
```

Open http://localhost:5100. No database setup is required to demonstrate the existing GUI. All 21 routes still read demo fixtures; the SQL below is a separate Phase 1 submission.

For a clean write-test run, use a new prefix with the runner below. It creates a separate database for each suite, loads schema/seed/queries, executes that suite, and runs read-only verification afterwards. Tests intentionally advance identity counters even when inserts roll back. Never run the write tests against the dataset intended for backup. Existing database names are refused and no database is dropped automatically.

```bash
./scripts/test-database.sh MizanFinal
# Use another prefix, such as MizanRepeat, for a later rerun.
```

After the final pristine dataset passes `verify.sql`, create and export the backup:

```bash
./scripts/sql.sh master database/backup.sql
mkdir -p submission
docker cp sqlserver:/var/opt/mssql/backup/Mizan.bak submission/Mizan.bak
sha256sum submission/Mizan.bak
```

To restore the delivered backup, copy it into SQL Server's readable backup directory, then restore under an unused database name. `restore-test.sql` uses `MizanRestoreTest` and refuses to overwrite an existing database. To repeat on the same server, choose a new target name and new MOVE file paths in a copy of that script.

```bash
docker cp submission/Mizan.bak sqlserver:/var/opt/mssql/backup/Mizan.bak
docker exec -u 0 sqlserver chown mssql:root /var/opt/mssql/backup/Mizan.bak
docker exec -u 0 sqlserver chmod 640 /var/opt/mssql/backup/Mizan.bak
./scripts/sql.sh master database/restore-test.sql
./scripts/sql.sh MizanRestoreTest database/verify.sql
./scripts/sql.sh MizanRestoreTest database/tests/reads.sql
```

The backup is a local submission artifact ignored by Git. Keep it with the four required SQL files and the runnable GUI source when preparing the course submission.

## Actual dataset counts

These are the validated pristine `Mizan` counts. All major tables meet the agreed minimum. See [seed cases](seed-cases.md) for IDs, dates, raw metrics and status history.

| Table | Rows | Table | Rows |
| --- | ---: | --- | ---: |
| User | 44 | Portfolio | 41 |
| Portfolio_Holding | 43 | Transaction | 129 |
| Company | 40 | Stock | 40 |
| Price_Quote | 80 | Financial_Statement | 45 |
| Financial_Metric | 450 | Compliance_Result | 80 |
| Rule_Evaluation | 320 | Ruling | 67 |
| Company_Activity | 120 | Compliance_Result_Activity | 120 |
| Alert | 42 | Report | 40 |
| Sector | 6 | Business_Activity | 3 |
| Compliance_Standard | 2 | Compliance_Rule | 8 |
| Metric_Definition | 10 | | |

The stock mix is 14 Compliant, 13 Non-compliant and 13 Under review. Alerts contain 16 open, 13 handled and 13 dismissed. There are 13 latest results awaiting a ruling, five corrected statement versions, one empty portfolio and one closed holding.

## Executable screen mapping

`database/queries.sql` is the single application-query submission: 36 procedures and one table-valued parameter type. It is assembled by concatenating the two owned fragments after a short header. Sample calls are comments, so installing the file performs no application writes. To change it, edit the appropriate fragment and regenerate the combined file.

| Screens | Procedures |
| --- | --- |
| Stock screener, details | `StockScreener`, `StockDetails` |
| Investor dashboard | `InvestorDashboard` |
| Portfolio list, details, transaction modal | `InvestorPortfolios`, `InvestorPortfolioDetails`, `InvestorCreatePortfolio`, `InvestorRecordTransaction` |
| Alerts | `InvestorAlerts`, `InvestorSetAlertState` |
| Reports and metadata download lookup | `InvestorReports`, `InvestorCreateReport`, `InvestorReportData` |
| Scholar review queue and result/ruling | `StaffReviewQueue`, `StaffResult`, `ScholarRuling` |
| Manual screening | `ScholarManualScreen` |
| Activity listing and versioned writes | `StaffActivities`, `ScholarVersionActivity`, `ScholarSaveActivitySnapshot` |
| Statements and correction | `StaffStatements`, `ScholarAddStatement` |
| Scholar standards/rules | `StaffStandards`, `ScholarNewStandard`, `ScholarAddRule` |
| Admin standards/rulings oversight | `StaffStandards` with Admin actor; no Admin mutation |
| Admin users | `AdminUsers`, `AdminCreateUser`, `AdminEditUser` (includes email and suspension) |
| Admin companies/sectors | `AdminCompanies`, `AdminAddSector`, `AdminAddCompany`, `AdminMergeSectors` |
| Admin stocks/prices | `AdminStocks`, `AdminAddStock`, `AdminAddQuote` |
| Shared role checks | `RequireInvestor`, `StaffRequireRole` |
| Welcome and account screens | Welcome needs no personalized query; real registration, password verification and login are deferred. |

Private reads and writes check an active role and Investor ownership. The actor ID is an explicit teaching input; future server authentication must supply it from the signed-in identity and restrict direct database access. These procedures do not authenticate a person who supplies another user's ID.

Activity writes preserve history. `ScholarVersionActivity` changes one known classification while preserving a complete breakdown. `ScholarSaveActivitySnapshot` accepts a table of names, descriptions, shares and classifications, requires a 100% total, and saves a whole new version, including newly described business activities. Adding a positive share requires explicit redistribution. The current single-row preview form will need an adapter and appropriate redistribution controls during the separate integration task; the SQL does not silently reduce another activity's share.

`ScholarAddStatement` stores six raw figures and optional supplied ratio measurements. It does not automatically screen every company listing: call `ScholarManualScreen` explicitly for each desired stock with an active standard and matching quote/activity snapshot. Missing required ratio metrics reject screening. No background feed or screening scheduler was introduced.

The SQL alert action archives immediately on dismissal, preserving the timestamp in `archived_at`. This is a recorded divergence from the PDF's 30-day archive wording; no dismissal timestamp or scheduler was added. Seed dismissed alerts have no archive timestamp because no archive job is simulated. A future integration must settle that timing before claiming 30-day automation. SQL quote writes also reject future timestamps, while the disconnected preview accepts a broader demonstration date range. SQL transactions append on or after the latest portfolio transaction so weighted costs remain explainable without replaying backdated edits.

Reports store a request and return **current** scoped data, rather than immutable historical document contents. No report PDF is stored or generated. New Admin user rows are unusable login metadata; no invitation is sent.

## Actual integrated verification (DB-03)

The DDL first passed on empty `Mizan` before the seed/query tasks began: 21 tables, 40 FKs, 44 CHECKs, 17 UNIQUE keys. `schema.sql`, `seed.sql`, then `queries.sql` executed successfully on `Mizan`; all screen read procedures executed through `database/tests/reads.sql`. Installing queries left the seed counts unchanged.

The following command exited 0:

```bash
./scripts/test-database.sh MizanFinal > /tmp/mizan-final-tests.log 2>&1
```

It created four unused databases, installed the final schema/seed/queries into each, and ran:

| Database suffix / suite | Actual outcome |
| --- | --- |
| `constraints_Test` | 9 expected constraint rejections: zero/multiple report scopes, duplicate email/ticker, mismatched standard, holding and quote contexts, invalid share and negative quantity. |
| `investor_Test` | All reads and positive assertions passed; 39 exact-error rejections. Weighted cost, close/reopen identity, new holdings, non-compliant SELL, Under review BUY, alert transitions, three report scopes and ownership checked. |
| `staff_Test` | All reads/writes and state assertions passed; 37 exact-error rejections. Three screening outcomes, current versus historical rulings, alerts, reopened queue, correction/versioning, missing metrics, new activity descriptions, immutable definitions/standards, email edits, role history, reference writes and price precision checked. Successful writes rolled back. |
| `integration_Test` | Override → permitted BUY → confirm → rejected BUY → allowed SELL passed; both portfolio owners received status-change alerts. A new manual screening retained four evaluations and two activity links; a retrospective ruling did not replace the latest stock status. One additional expected BUY rejection. |

Total: **86 expected rejection cases**, plus asserted successful operations. Read-only `verify.sql` passed after each of the four suites, including weighted-cost replay, scopes, roles, standard/statement/activity consistency, timestamps, status caches, every table's minimum, `DBCC CHECKCONSTRAINTS` and `DBCC CHECKDB`. No constraint violations or corruption were reported. Re-running the seed on a populated seed-check database also rejected before insertion, and subsequent validation passed.

The final pristine `Mizan` was checked separately after the write suites:

```bash
./scripts/sql.sh Mizan database/tests/reads.sql > /tmp/mizan-pristine-reads.txt
./scripts/sql.sh Mizan database/verify.sql > /tmp/mizan-pristine-final-verify.txt
```

Both passed. The backup source never ran the mutating test suites. Test databases remain local and disposable; pre-existing unrelated databases were preserved.

Frontend regression: `./scripts/run-demo.sh` built successfully with **0 warnings / 0 errors**, started Development on port 5100, and `python scripts/smoke.py` passed **165 requests**. Production started using the existing local ASP.NET runtime on port 5101 and `python scripts/smoke.py --base http://localhost:5101 --production` passed **44 requests**. The global SDK still lacks ASP.NET Core; the delivered run script handles the existing local runtime. A premature Development smoke attempt before startup and a direct Production launch with the incomplete global runtime failed; both were rerun successfully using the documented startup path. Browser/pixel/accessibility checks were not rerun because frontend code was unchanged; prior results are in the frontend handoff.

Final manual acceptance remains with the user: run the GUI and follow the frontend checklist, inspect a stock and owned portfolio in SQL, try a rejected purchase/report on a disposable test database, restore the exported backup under a new name, and compare counts. SQL Server integration, real authentication, automated feeds/jobs and actual report files remain separate work. Lab-engine compatibility and user manual acceptance are unverified.

## Actual backup and restore (DB-04)

The full COPY_ONLY backup with CHECKSUM and compression completed successfully after DB-03. SQL Server processed 970 pages; `RESTORE VERIFYONLY WITH CHECKSUM` reported a valid backup. The exported artifact is **`submission/Mizan.bak`**, **921,600 bytes**, intentionally ignored by Git. SHA-256:

```text
c7c75cb4e2ebae276d95ca03f79c1efdf31b277067f5f8798801fe93c0ae41e6
```

The exported file was copied back into the container and restored, so the tested restore used the delivered artifact. Copying back initially changed file ownership and SQL Server rejected access before restoring anything. Correcting ownership to `mssql:root` and mode `640` resolved it; those commands are included above. The corrected restore completed successfully as **`MizanRestoreTest`**, with separate `.mdf` and `.ldf` paths and no overwrite of an existing database.

Actual successful commands, after the backup/export commands already listed:

```bash
docker cp submission/Mizan.bak sqlserver:/var/opt/mssql/backup/Mizan.bak
docker exec -u 0 sqlserver chown mssql:root /var/opt/mssql/backup/Mizan.bak
docker exec -u 0 sqlserver chmod 640 /var/opt/mssql/backup/Mizan.bak
./scripts/sql.sh master database/restore-test.sql > /tmp/mizan-restore-results.txt 2>&1
./scripts/sql.sh MizanRestoreTest database/verify.sql > /tmp/mizan-restore-verify.txt 2>&1
./scripts/sql.sh MizanRestoreTest database/tests/reads.sql > /tmp/mizan-restore-reads.txt 2>&1
sha256sum submission/Mizan.bak
docker exec sqlserver sha256sum /var/opt/mssql/backup/Mizan.bak
```

Both checksum commands returned the value above. Every restored table count equals its pristine source count: **21 tables, 1,730 rows total**. The restored database passed every `verify.sql` check, both DBCC commands, and all screen read procedures; all 36 installed procedures and the activity input type were present. Source and restore are ONLINE at compatibility level 170 on SQL Server `17.0.5065.9`. Backup metadata confirms `is_copy_only=1` and `has_backup_checksums=1`.

No SQL execution, backup or restore blocker remains. A restore to the course lab is unverified because its engine version is unknown. A SQL Server 2025 backup cannot restore onto an older engine; use the scripts on an appropriate instance and produce a compatible backup there if the lab requires an older version. The existing `.NET 10` GUI source was preserved, and no remote was added or push performed. The pre-existing untracked `docs/backend-tasks.md` remains untouched and outside the task commits.

## Task status and local integration commits

Each worker used an isolated local worktree. The lead reviewed and integrated the following actual commits onto the original `main` branch; worker hashes differ from these cherry-picked integration hashes.

| Task | Outcome / principal files | Integration commit |
| --- | --- | --- |
| DB-00A | Connection and scratch database test passed; `docs/sql-server-environment.md` | `1bb7648` · `docs: verify local SQL Server environment` |
| DB-00B | Empty-database DDL and integrity passed; `database/schema.sql`, `docs/schema-decisions.md` | `32e23c3` · `feat: define Mizan SQL Server schema` |
| DB-00C | All 22 screen states mapped; initial `docs/backend-handoff.md` inventory | `7de20ee` · `docs: map Phase 1 SQL to approved screens` |
| DB-01 | All 21 tables seeded, repeatability and business checks passed; `database/seed.sql`, `docs/seed-cases.md` | `c682dcc` · `feat: seed reproducible Mizan classroom data` |
| DB-02A | 13 Investor/read procedures and 39 rejections tested; `database/fragments/investor.sql`, `database/tests/investor.sql` | `57fb3a9` · `feat: add tested investor SQL procedures` |
| DB-02B | 23 staff procedures/type and 37 rejections tested; `database/fragments/staff.sql`, `database/tests/staff.sql` | `ac2ff53` · `feat: add scholar and admin SQL procedures` |
| DB-03 | Combined queries, four fresh test suites and pristine checks passed; `database/queries.sql`, `database/verify.sql`, tests and runners | `a13f376` · `test: integrate and verify Mizan database workflows` |
| DB-04 | Exported backup restored and validated; backup/restore scripts, README and final handoff | Final local commit titled `docs: deliver verified Mizan database backup`; exact hash is reported in the final response and `git log -1 --oneline`. |

For the project discussion, explain why a rule evaluation uses two composite FKs to enforce one standard, why a trade and cached holding update are atomic, and why a historical screening links immutable statement/activity versions. The verification script independently replays costs rather than trusting cached totals. The full activity input is simply a small table of rows submitted together, with a 100% total checked before saving its next version.
