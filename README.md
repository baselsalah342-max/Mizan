# Mizan

An ASP.NET Core .NET 10 Razor Pages project for Sharia stock screening and portfolio management using Microsoft SQL Server. Account registration, authentication, role access and Admin user management write to SQL Server. The stock screener and stock details read listings, quotes and screening results from SQL Server. The setup includes fictional seed data, and staff can record their own inputs. The investor dashboard, portfolios, holdings and Buy/Sell history use SQL Server by signed-in owner. New investors start with an empty portfolio list. Alerts and report history use SQL Server by signed-in owner, and saved reports can be downloaded as HTML. Scholar screening and ruling workflows, Administrator reference data and managerial reporting also use SQL Server. Wallet remains a labeled preview.

## Run on Windows

Use the .NET 10 SDK/runtime, SQL Server LocalDB and `sqlcmd`. From the repository root, choose a new database name, or install the account procedures into your existing Phase 2 database.

```powershell
# New database only. Refuses to overwrite an existing database.
./scripts/setup-localdb.ps1 -Database MizanDevelopment

# Existing database only. Apply the migrations and update the stored procedures.
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -C -b -d MizanDevelopment -i database/portfolio-requests.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -C -b -d MizanDevelopment -i database/report-requests.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -C -b -d MizanDevelopment -i database/alert-retention.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -C -b -d MizanDevelopment -i database/queries.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -C -b -d MizanDevelopment -i database/accounts.sql
sqlcmd -S '(localdb)\MSSQLLocalDB' -E -C -b -d MizanDevelopment -i database/staff-workbench.sql

# LocalDB uses Windows authentication. This is a local development connection.
$env:ConnectionStrings__Mizan = 'Server=(localdb)\MSSQLLocalDB;Database=MizanDevelopment;Integrated Security=true;Encrypt=true;TrustServerCertificate=true'
$env:ASPNETCORE_ENVIRONMENT = 'Development'
```

For a different SQL Server, use that instance's connection settings. Supply connection credentials through secure configuration outside Git.

Create the first Administrator from the terminal. Choose a new email for the first account and enter a password of at least 12 characters at the hidden prompt. The bootstrap refuses subsequent runs once an Administrator with a usable password exists. The old fictional seed accounts have deliberately unusable passwords.

```powershell
dotnet run --no-launch-profile -- --bootstrap-admin
dotnet run --no-launch-profile --urls http://localhost:5100
```

Open http://localhost:5100. Stop an older Mizan instance before rebuilding into its default output directory. Use HTTPS and a restricted SQL account in Production. Grant the production application only the procedure execution permissions needed for its assigned features. Run first-Administrator bootstrap with separate deployment credentials that have permission to execute `AccountBootstrapAdmin`.

## Account permissions

- Public sign-up creates an **Investor** with optional risk level. Investors access Dashboard, Stocks, Portfolios, Alerts, Reports and Wallet.
- **Sharia Analysts** access the review queue, screening results, manual screening, activities, financial statements and standards. Administrators provision Analyst accounts.
- **Administrators** create, edit and suspend accounts through **Admin → Users**. They can provision additional Administrators. Standards and rulings are read-only in the Admin workspace.
- Sign-in sets an ASP.NET Core authentication cookie using the role stored in SQL Server. Protected pages require that role on both GET and POST. The app checks the database on authenticated requests so a suspension, role change or password change invalidates an existing session. All roles can change their password. Sign-out uses a form POST.

Manually verify by signing up as an Investor, then attempting to open `/Admin/Users`. Sign in as the first Administrator and create a Sharia Analyst account. Sign in as the Analyst and open the review queue. Suspend the Analyst from a separate Admin session and reload the queue. The Analyst must sign in again, and the suspended account cannot sign in.

## Portfolios and transactions

Sign in as an Investor and open **Portfolios** to create a portfolio. Open the portfolio and record a Buy or Sell with the stock, quantity, unit price in EGP and trade time in UTC. The same form can be reached from a stock's details. The dashboard, position values and transaction history refresh from SQL Server after a successful submission.

SQL Server records the transaction and updates the holding in one operation. Buys update weighted-average cost, sales preserve the unit cost of the remaining shares, and a full sale closes the position while retaining its history. The accepted trade time is on or after the portfolio opening and its latest recorded trade. SQL rejects overselling, future trades, and buying a stock with a current Non-compliant status. Investors can sell Non-compliant holdings they already own. Retrying the same form and trade data returns the original record without changing the holding again.

For manual acceptance, create two Investor accounts. Create a portfolio and record a Buy and partial Sell in the first account. Reload to check the balance and history. In the second account, enter the same portfolio URL and confirm that it is unavailable. Check that the second account's portfolio list and dashboard show only that account's data.

## Alerts and reports

**Alerts** lists the signed-in Investor's Open, Handled, Dismissed and Archived alerts. The SQL screening and ruling procedures create alerts when a held stock changes compliance status. The Investor can mark an open alert handled or dismiss it. A dismissal records its UTC time. After 30 days, the alert appears in Archived. The app checks at startup, hourly while running, and whenever an investor opens Alerts. Repeating a dismissal preserves the recorded time. The upgrade keeps legacy archived alerts in history and gives previously unarchived dismissals without a known date a full retention period.

**Reports** offers a Compliance summary or Stock detail report for exactly one owned portfolio, listed stock, or company. Choose Summary only or include evaluated rules and business activities. The saved selection appears in Report history and can be opened or downloaded as a standalone HTML file. Browser printing can produce a PDF. The document displays the saved request time and the data retrieval time because future downloads use current data. Repeating the same valid generation request returns the original saved selection.

For manual acceptance, generate a portfolio report and a stock report, verify their contents, download the files and open them locally. Authenticate as another Investor and confirm the saved report URLs return 404. When a SQL screening or ruling changes the status of a held stock, check that only investors with an affected holding see the alert, then mark one handled and dismiss another.

## Staff workflow

1. As Admin, create a sector and company, add a listing, and record a price quote. Reference data and the history of quotes are stored in SQL Server.
2. As a Sharia Analyst, add a financial statement and supply the metrics required by your standard. A correction saves a new version and archives the previous one. Create and publish a standard version with rules, then save a complete company activity breakdown totaling 100% for that active version.
3. Saving or correcting the most recent statement period automatically screens the company's listings with recorded quotes, supplied metrics, and applicable active standards. Screening prefers each listing's previous active standard when the company has activity records for it, otherwise the newest eligible standard by ID. The save reports missing inputs for skipped listings. Older statements preserve current screening. Analysts can also run manual screening and view stored evaluations and activities. Save a ruling with a justification. SQL updates the effective status for the latest result and alerts holders when that status changes.
4. As Admin, look at the read-only Standards and rules page and download the managerial CSV from the dashboard. Quote freshness means missing a recorded quote or having one older than seven days.

## Decisions to revisit

- **Market data.** Choose the approved source for real listings, prices and screening inputs. This phase keeps manual entry and the existing labeled seed data. Automatic financial feeds and automatic derivation of market-cap ratios remain deferred.
- **Wallet funding.** Choose the verified bank-transfer workflow or a specific payment provider. The existing wallet preview stays in place pending this decision.

## Database and verification

Fresh setup runs `schema.sql`, `portfolio-requests.sql`, `report-requests.sql`, `alert-retention.sql`, `seed.sql`, `queries.sql`, `verify.sql`, `database/tests/reads.sql`, `accounts.sql` and `staff-workbench.sql`. The original Phase 1 schema uses 21 tables and 36 stored procedures. The separate account script installs the Phase 2 account procedures. If packaging a backup for the course, create it after applying the current scripts and test restoring it on the target SQL Server version.

The [frontend handoff](docs/frontend-handoff.md) and [database handoff](docs/backend-handoff.md) document the original Phase 1 demo and verification. The older `scripts/smoke.py` and `scripts/browser-smoke.cjs` were written for that unauthenticated preview. For current Investor, Analyst and Admin workflow verification, build the app and run `python scripts/auth-smoke.py` against a freshly seeded LocalDB database named `MizanAuthVerification` (an optional suffix is allowed). Set the connection string to that database first. The test creates its own Administrator and other disposable accounts. Use `--production` to test HTTPS locally with an ASP.NET development certificate and `--localdb-alerts` to exercise the SQL alert producer in that disposable LocalDB database. See [design decisions](docs/design-decisions.md) for the screen history and [backend handoff](docs/backend-handoff.md) for the stock and other data contracts.
