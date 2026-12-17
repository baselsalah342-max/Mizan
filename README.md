# Mizan

An ASP.NET Core Razor Pages frontend for a university Sharia stock-screening and portfolio project. All eight stocks, statements, holdings, alerts and users are fictional. Mutation, account, screening and report actions are simulated. Most previews reset on navigation or reload; the development Wallet funding outcome lasts for the demo session or until the app restarts.

## Run

From this repository:

```bash
./scripts/run-demo.sh
```

Open **http://localhost:5100**. Use the green **Development-only preview** bar to enter Investor, Scholar or Admin. Sign-in and registration validate fields without creating or authenticating an account. Public registration is investor-only and Risk level is optional.

Requires the .NET 10 SDK and ASP.NET Core 10 runtime. This machine has SDK **10.0.114**, but its global installation lacks the ASP.NET runtime. A local runtime **10.0.16** was installed at `$HOME/.local/share/mizan-dotnet`; the run script selects it automatically. It uses the global runtime on machines where that runtime is present. The project permits the missing optional pruning manifest in this distro's SDK through `AllowMissingPrunePackageData`.

On another machine with a complete .NET installation, the equivalent command is:

```bash
ASPNETCORE_ENVIRONMENT=Development dotnet run --no-launch-profile --urls http://localhost:5100
```

`MIZAN_URLS=http://localhost:5200 ./scripts/run-demo.sh` changes the listening address. `MIZAN_DOTNET_ROOT` can select another local runtime installation.

## Code to explain in the discussion

- **Views and layout:** `Pages/*.cshtml` render their PageModel data. `_Layout` provides role navigation and shared chrome; `_AccountLayout` provides the account layout; `_Status` adds a shape and word to each status. Shared CSS tokens, local Instrument Sans font and JavaScript are under `wwwroot/`.
- **Requests and validation:** a GET handler loads a fictional record or filters rows. A POST handler binds input, validates fields and allowed identifiers, then returns either field errors or explicitly simulated feedback. Razor forms include antiforgery tokens. For a concrete example, follow `Pages/Portfolios/Details.cshtml.cs` into `_AddTransaction.cshtml`: a Sell cannot exceed the sample holding, invalid input reopens the dialog, and valid input does not modify the fixtures.
- **Rules and data:** `Demo/` contains shared stock, activity, statement, portfolio and alert fixtures. Portfolio values equal quantity times sample price; both the dashboard and portfolio pages use the same holdings. `ScreeningRule.Passes` applies the inclusive threshold. `Pages/Reports/ReportScope.cs` validates one scope and one matching target. `StatementInput.Validate` checks relationships between the financial figures without depending on HTTP.
- **Preview boundary:** `DevelopmentPreviewFilter` blocks all workspace GET and POST requests outside Development. The workspace role comes from the preview route, not a signed-in identity. Real authentication/authorization and SQL Server integration remain a separate assignment.

The fixed transaction demonstration date is **9 Dec 2026**. Dates after that day are rejected for transactions. Statement/activity dates are bounded by the request's UTC date. Monetary sample values use EGP. Screening ratios are illustrative fixtures, not calculations against live financial statements or price feeds.

## Verify

With the development app running:

```bash
python scripts/smoke.py
```

This uses only the Python standard library. It checks all page routes, internal navigation, valid and invalid forms, forged identifiers, overselling, statement relationships and read-only Admin standards. The final integrated run passed **165 requests**.

Optional Chromium checks require Node and Playwright; no Node dependency is needed to run the app. The tools used for this run are outside the repository:

```bash
NODE_PATH=/tmp/mizan-browser/node_modules node scripts/browser-smoke.cjs
```

The script checks all 21 routes at 1440, 390 and 320 pixels and exercises the transaction modal, report scope, account validation and keyboard ruling controls. Screenshots are written to `/tmp/mizan-screenshots` by default.

Production verification was run with the local runtime on port 5101:

```bash
ASPNETCORE_ENVIRONMENT=Production "$HOME/.local/share/mizan-dotnet/dotnet" bin/Debug/net10.0/Mizan.dll --urls http://localhost:5101
# In a second terminal:
python scripts/smoke.py --base http://localhost:5101 --production
```

All **44 production requests** passed: public pages remain available, preview entry links are absent, and direct workspace GET/POST requests return 404, including case-varied paths and POSTs with valid antiforgery tokens.

## Manual acceptance

1. Welcome → Sign in / Register: submit empty and invalid fields, mismatched passwords, and valid registration with Risk level blank.
2. Investor: filter stocks, open a stock, follow Add to portfolio, toggle Buy/Sell, cancel, try overselling and submit a valid preview. Open all portfolio details, alert tabs and report scopes.
3. Scholar: open a queue result, use keyboard ruling choices, enter a long justification, return to the queue, preview manual screening, inspect statement versions/corrections and open Standards and rules.
4. Admin: inspect Users and their preview actions, Companies and sectors, and Stocks and prices. Confirm Standards and rules / Recent rulings have no mutation controls.
5. Desktop and narrow widths: check tab order, focus, wrapped descriptions/justifications, intact dates, table scrolling, and spacing between Limit/Result and Share/Classification. Confirm all simulated feedback is clear.

All 22 approved screen states are covered. Final user acceptance, other browser engines and a full screen-reader audit remain unverified. No real accounts, frontend persistence, financial feeds or report files are implemented. There are no outstanding frontend build or interaction blockers. The separate Phase 1 SQL Server submission is complete; the GUI continues to use its existing fixtures.

See [screen coverage, task outcomes and commit hashes](docs/frontend-handoff.md), [the task plan](docs/frontend-tasks.md), and [design conflict decisions](docs/design-decisions.md). The approved source is `.design/UI_UX.pdf`; it remains local and ignored. No remote was added and nothing was pushed.

## Phase 1 SQL Server submission

The four reproducibility files are `database/schema.sql`, `database/seed.sql`, `database/queries.sql` and `database/verify.sql`. The tested local backup is `submission/Mizan.bak` (ignored by Git). All 21 modeled tables contain fictional data; every agreed major table has at least 40 rows. The restored copy passed count, business-rule, integrity and screen-query checks.

The existing Docker container runs SQL Server 2025; the backup requires SQL Server 2025 or newer. See the [backend handoff](docs/backend-handoff.md) for exact counts, screen/procedure mapping, setup and restore commands, test results, recorded design differences and commit hashes.

```bash
# Validate the existing pristine local database:
./scripts/sql.sh Mizan database/verify.sql
# Repeat all write suites on fresh databases (choose an unused prefix):
./scripts/test-database.sh MizanRepeat
```

The SQL submission and demo run independently. Connecting Razor Pages to SQL Server and implementing real authentication remain separate tasks.
