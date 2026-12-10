# Mizan frontend task plan

## Run goal

Deliver the approved Mizan frontend in a single coordinated run. The lead integrates small tasks locally and hands over one runnable app for the user's manual testing. See [AGENTS.md](../AGENTS.md) for the working agreement.

The visual reference is [.design/UI_UX.pdf](../.design/UI_UX.pdf). The canonical inventory below covers the 22 application screens in the approved handoff, including the Add transaction modal and the separate Scholar and Admin standards views. Verify it against the PDF in the repository during FE-00. Foundations pages in the PDF define reusable styles and components. They do not require public routes. Routes below are the agreed starting map; reuse equivalent routes if the project already provides them.

## Task board

| ID | Depends on | Scope and file ownership | Acceptance checks |
| --- | --- | --- | --- |
| FE-00 | — | **Lead — inventory and baseline.** Inspect Git, `.design/UI_UX.pdf`, SDK, and existing project. Own baseline housekeeping and this task board. | Confirm the PDF is readable, reconcile the screen inventory, identify existing work, and create a local baseline only if the initialized repo has no commit and needs one. |
| FE-01 | FE-00 | **Shared shell and components.** Own the project scaffold if needed, `Program.cs`, `Pages/Shared/`, shared imports/start files, base CSS and the shared fixture setup. | App builds and starts. Public/account and signed-in layouts, role navigation, form controls, status pills, tables, and spacing are consumable by feature tasks. Shared demo role entry points are explicitly labeled and development-only when live auth is absent. |
| FE-02 | FE-01 | **Welcome, Login, Register.** Own `Pages/Index.cshtml` and `Pages/Account/`. | Implement Welcome, Sign in and Create account. Navigation works, investor registration keeps Risk level optional, and form validation shows useful field errors. No demo screen claims a real account was created. |
| FE-03 | FE-01 | **Investor Dashboard and stock screening.** Own `Pages/Investor/` and `Pages/Stocks/`. | Implement the Dashboard, Stock screener and Stock details. Opening a sample stock shows the matching result, rule details and activities. Check search, filters where shown, status and price formatting, and links from the dashboard. |
| FE-04 | FE-01 | **Investor portfolios and transactions.** Own `Pages/Portfolios/` and the Add transaction modal. | Implement the portfolio list, details, and Add transaction state. Holdings and transactions are visible. Buy/Sell, stock, quantity, price, date, and validation are clear. Test opening, cancelling, and submitting the demo modal. |
| FE-05 | FE-01 | **Investor alerts and reports.** Own `Pages/Alerts/` and `Pages/Reports/`. | Implement Alerts and Reports. Check alarm states and row actions, and enforce one selected report scope in the form. Any demo action clearly shows preview behavior. |
| FE-06 | FE-01 | **Scholar review flow.** Own `Pages/Analyst/Queue*`, `Pages/Analyst/Result*`, and `Pages/Analyst/Manual*`. | Implement Review queue, Result and ruling, and Manual screening. Open a result from the queue. Justification wraps, ruling choices are usable with the keyboard, and a return path exists. Show screening outcome as a demo if live screening is unavailable. |
| FE-07 | FE-01 | **Scholar activities and statements.** Own `Pages/Analyst/Activities*` and `Pages/Analyst/Statements/` or equivalent statement routes. | Implement Company activities, Financial statements, and Add statement. Check classification and percentage spacing, dates, statement selection and version labels, and input validation. |
| FE-08 | FE-01 | **Scholar standards.** Own `Pages/Analyst/Standards*`. | Implement the editable Scholar Standards and rules view. Version and rule controls are visible in the Scholar workspace and respond with the appropriate UI or clearly labeled preview. |
| FE-09 | FE-01 | **Admin users.** Own `Pages/Admin/Users*`. | Implement Users and the approved list actions. Check search, role/status filters, empty results, and clear demo feedback. Use readable action spacing next to Created dates. |
| FE-10 | FE-01 | **Admin oversight and reference data.** Own `Pages/Admin/Standards*`, `Pages/Admin/Companies*`, and `Pages/Admin/Stocks*`. | Implement read-only Standards and rules with Recent rulings, Companies and sectors, and Stocks and prices. Admin standards have no mutating controls. Check company and sector states, and date and price spacing. |
| FE-11 | FE-02 through FE-10 | **Lead — integration and handoff.** Own final shared wiring, regression fixes, documentation, and task status. | Confirm coverage of all 22 screens, integrate local task commits, run build and route/interaction checks, record unverified items, and deliver the run command and manual test checklist. |

Tasks may create feature-specific partials, scripts, and fixture files under their own feature areas. Changes in shared layouts, common CSS, startup or central fixture contracts belong to the lead or the foundation owner. Coordinate a shared change with that owner before editing.

## Code review for every task

- Verify that Razor markup renders view data and PageModels keep request handling focused.
- Check that shared business rules are centralized, demo fixtures stay outside markup, and server-side rules stay out of client JavaScript.
- Reuse the shared layout, partials, and CSS tokens. Review naming, duplication, error handling, and any new dependency.
- The worker explains the main responsibility boundaries in the handoff. The lead checks those boundaries when integrating the task.

## Execution order and checkpoints

1. **Baseline and foundation.** Finish FE-00 and FE-01 locally. Give workers the latest integrated baseline and shared component contracts.
2. **Feature work.** Run FE-02 through FE-10 in parallel only with disjoint ownership and isolated local worktrees or branches. Split an oversized task into smaller subtasks if needed and record them here. Keep the lead responsible for integration.
3. **Integration.** Review each task diff, integrate its local commit, and verify the integrated app. Resolve routine wiring or styling regressions before the handoff.
4. **User acceptance.** FE-11 prepares the app and checklist for the user. Mark each task as pending, in progress, done, or blocked, with actual commit hashes and check results when available.

## Manual acceptance checklist

- Start the app with the reported command. In a browser, check Welcome → Sign in and Welcome → Register. Submit missing or invalid fields, including mismatching passwords if password confirmation is present.
- In the Investor workspace, open a stock and a portfolio, toggle Buy/Sell, cancel the modal, check alert states, and switch the report scope.
- In the Scholar workspace, open a queue row, verify that a long Justification wraps, return to the queue, and open Standards and rules.
- In the Admin workspace, confirm that Standards and rules and Recent rulings are read-only. Open Users, Companies and sectors, and Stocks and prices.
- On desktop and a narrow viewport, check tab order, visible focus, scrolling within wide tables, and the gaps between **Limit / Result**, **Share / Classification**, and values, statuses, and dates.
- Verify that demo states are labeled. Real authentication, persistence, SQL Server operations, and dashboards outside the approved screen inventory require a separate assignment.

## Final handoff

Report the app project and run command, task and screen coverage, actual build and smoke-test results, local commit hashes, the manual checklist, and any blocked or unverified items. Keep the completed front end in the local repository. The user handles any later submission or push.

## Completed run status

All tasks FE-00 through FE-11 are **done** for implementation and automated checks; final user acceptance is pending. FE-00/01 used baseline `f9eaace`; the final integrated code is `c6c7831`. See [the handoff](frontend-handoff.md) for each task's actual integrated commit hash, all 22 screen states, outcomes and discussion points.

Final results: `dotnet build` passed with zero warnings/errors; the delivered run script starts the app; 165 Development HTTP requests and 44 Production requests passed. Chromium checked every route at 1440/390/320px plus modal, keyboard and validation interactions, with no page overflow or JavaScript errors. No frontend blockers remain. Authentication, SQL Server and persistence remain outside scope.
