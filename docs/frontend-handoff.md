# Frontend handoff

FE-00 through FE-11 are complete for implementation and automated verification. Final manual acceptance belongs to the user. The app is `Mizan.csproj`, targeting `net10.0`; run `./scripts/run-demo.sh` and open http://localhost:5100.

## Approved coverage

The approved `.design/UI_UX.pdf` has five foundation pages and 22 application screen states. The transaction modal is a state of portfolio details, so there are 21 page routes.

| PDF | Screen | Route or state |
| --- | --- | --- |
| 6 | Sign in | `/Account/Login` |
| 7 | Create account | `/Account/Register` |
| 8 | Welcome | `/` |
| 9 | Investor dashboard | `/Investor` |
| 10 | Stock details | `/Stocks/Details?ticker=NDFD` |
| 11 | Portfolios | `/Portfolios` |
| 12 | Portfolio details | `/Portfolios/Details?id=1` |
| 13 | Add transaction | `/Portfolios/Details?id=1&add=true` |
| 14 | Alerts | `/Alerts` |
| 15 | Reports | `/Reports` |
| 16 | Review queue | `/Analyst/Queue` |
| 17 | Stock screener | `/Stocks` |
| 18 | Result and ruling | `/Analyst/Result?ticker=CLOG` |
| 19 | Manual screening | `/Analyst/Manual` |
| 20 | Company activities | `/Analyst/Activities` |
| 21 | Financial statements | `/Analyst/Statements` |
| 22 | Add statement | `/Analyst/Statements/Add` |
| 23 | Scholar standards | `/Analyst/Standards` |
| 24 | Users | `/Admin/Users` |
| 25 | Admin standards / rulings | `/Admin/Standards` |
| 26 | Companies / sectors | `/Admin/Companies` |
| 27 | Stocks / prices | `/Admin/Stocks` |

## Validated local task commits

These are the actual hashes on the integration branch `main`; worker commits were reviewed and locally cherry-picked, so their original worktree hashes differ. Each feature was built and checked before its task commit. FE-00 and FE-01 share the initial project baseline because no app or commit existed before the run.

| Task | Outcome and main files | Integration hash | Message |
| --- | --- | --- | --- |
| FE-00 / FE-01 | Done: readable PDF, inventory, scaffold, shell, preview gate, tokens, components; `Program.cs`, `Pages/Shared/`, `Demo/` | `f9eaace` | `feat: establish Mizan frontend foundation` |
| FE-02 | Done: account validation, optional risk, Welcome navigation; `Pages/Account/`, `Pages/Index*` | `9a1d9c4` | `feat: build welcome and account demo pages` |
| FE-03 | Done: stock search/filters/details, rule rings, dashboard; `Pages/Investor/`, `Pages/Stocks/` | `edebf39` | `feat: build investor dashboard and stock screening` |
| FE-04 | Done: portfolios, totals, create preview, transaction modal; `Pages/Portfolios/` | `8bcde92` | `feat: build investor portfolio pages and transaction preview` |
| FE-05 | Done: alert states/actions, exactly one report scope; `Pages/Alerts/`, `Pages/Reports/` | `2eb30a3` | `feat: build investor alerts and report previews` |
| FE-06 | Done: queue, ruling validation, manual screening; `Pages/Analyst/Queue*`, `Result*`, `Manual*` | `77f8bdc` | `feat: build scholar review and manual screening` |
| FE-07 | Done: activity filters/preview, statement selection/corrections/validation; `Pages/Analyst/Activities*`, `Statements/` | `61cd31b` | `feat: build scholar activities and statements` |
| FE-08 | Done: version selection and version/rule preview dialogs; `Pages/Analyst/Standards*` | `07a8fda` | `feat: build scholar standards and rule previews` |
| FE-09 | Done: user filters, invite/edit/suspend previews; `Pages/Admin/Users*` | `c278aa9` | `feat: build admin user management preview` |
| FE-10 | Done: read-only oversight, company/sector and listing/quote previews; `Pages/Admin/Standards*`, `Companies*`, `Stocks*` | `50b910d` | `feat: build admin oversight and reference previews` |
| FE-11 | Done: shared fixtures, consistent linked totals, corrected query parameters, mobile containment, scripts, final regression | `c6c7831` | `fix: integrate shared demo data and responsive layouts` |

Six isolated local worktrees were used. Shared files remained under the lead's ownership. The Admin worker completed FE-09 and then FE-10 sequentially; the lead implemented FE-05 and FE-08. No remotes were configured or modified, no history was rewritten, and nothing was pushed. Build output, the local PDF and browser tooling remain outside commits.

## Verification results

- Final `dotnet build`: **success, 0 warnings, 0 errors**.
- App startup through the delivered run script: **success**, Development, http://localhost:5100.
- `python scripts/smoke.py`: **165 requests passed**. All 21 routes and linked navigation, all feature POST flows, optional-risk registration, missing/invalid input, duplicate report scope, mismatched report target, overselling, price precision, statement cross-field/correction checks, forged selections and Admin read-only standards.
- Production `scripts/smoke.py --production`: **44 requests passed**. Public pages available without preview links; every workspace GET and POST blocked, including valid antiforgery tokens and mixed-case route checks.
- Chromium `scripts/browser-smoke.cjs`: **passed** all routes at **1440, 390 and 320px**. No document overflow or JavaScript errors. Checked account field feedback, search/navigation, selected ticker carried into the modal, Buy/Sell/cancel/server validation, report scope, keyboard radio ruling selection, dialog Escape, and absence of Admin standards forms/buttons.
- Desktop and narrow screenshots inspected. Shared layout and individual feature workers also checked their relevant PDF pages. The final dashboard uses the approved three-ring pattern. Sample totals intentionally follow shared fixtures rather than contradictory PDF labels.
- Git staged/unstaged diffs, whitespace and ignored build outputs reviewed. Final manual acceptance remains pending.

## Discussion points

A transaction POST first loads the requested sample portfolio, then checks stock, transaction type, quantity, price and date. Sell quantities cannot exceed a holding. Invalid input returns the same view with the dialog open; valid input returns a preview message without changing shared fixtures. The view only renders data and controls.

One report scope and matching target are validated by focused C# code, independently of the browser's scope-switching JavaScript. Financial thresholds likewise share `ScreeningRule.Passes`; overall status can still depend on a ruling or prohibited activity. Portfolio totals and the dashboard now come from identical quantities and quotes.

## Outstanding and deliberately excluded

No implementation blockers remain. Final user manual acceptance is pending, including subjective design matching, focus/tab order and table spacing. Other browser engines, real assistive-technology testing and automated pixel comparison were not performed. Production authentication/authorization, SQL Server, persistence, real financial data and actual generated report files were outside scope and are not implemented.

The global ASP.NET runtime was absent. A local runtime was installed under `$HOME/.local/share/mizan-dotnet` for this environment; the run script documents and handles that fallback. Python and Playwright are optional verification tools, not app dependencies. See [README](../README.md) for exact run/test commands and the short manual checklist.
