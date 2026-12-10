# FE-07 preview decisions

The approved reference is PDF pages 20–22. The development-only role gate is provided by the shared foundation. These pages use fictional immutable feature fixtures and never save data or run screening.

The PDF's page 22 example corrects Cairo Logistics version 1 for 30 Sep 2026, while page 21 only lists its 31 Dec 2025 version. The implemented correction must match a current statement's company and period; selecting Preview correction prefills that actual statement. Archived versions remain inspectable but cannot be corrected directly. A new statement cannot duplicate an existing company/period.

The PDF claims 38 statements while displaying five. This feature provides precisely the five fictional rows, honestly labeled without inactive pagination. Activity fixtures include the PDF's Memphis Brewing example locally because the shared stock fixture does not contain that company.

The requested Add activity interaction is an inline preview form reached by a working link. Server validation checks known companies and classifications, a nonblank description, 0–100% revenue share and a nonfuture date. The table contains selected example activities, not an exhaustive revenue allocation, so shares are validated individually.

Statement metrics are required decimal amounts from zero to 1 quadrillion EGP. Non-compliant income cannot exceed revenue; liquid assets and interest-bearing deposits cannot exceed total assets. Debt is not capped at assets because liabilities can exceed assets. Period and activity dates accept 1 Jan 2000 through the UTC date of the request. Zero totals are accepted as requested; this feature never divides them or calculates screening ratios.

Razor renders the shared components; PageModels validate requests and selected fixture identifiers; StatementInput implements cross-field validation without depending on HTTP. FinancialFigures and immutable fixtures live outside markup. The student's discussion can follow one POST from bound input through ModelState to clearly simulated feedback.

## Worker validation

- `dotnet build`: passed, zero warnings/errors (net10.0).
- `/tmp/fe07-smoke.py`: 50 passing HTTP checks using real antiforgery cookies/tokens, covering normal, empty and forged filters; valid/missing/out-of-range activity inputs; selection and archive states; new/corrected/duplicate statements; missing, negative, nonnumeric and oversized financial metrics; date limits; cross-field validation; and unchanged fixture counts after submission.
- `/tmp/mizan-browser/fe07-check.cjs`: passed in Chromium. Exercised filter/reset, activity submission, statement selection, correction prefill/submission and rendered server validation. Five screen states had no document overflow at 390px; no JavaScript errors. Desktop and narrow screenshots were inspected.
- Production gate: all three owned routes returned HTTP 404 on GET and on POST with a valid antiforgery token.
- Ignore verification: `bin/`, `obj/`, and `.design/` remain ignored. Shared files were not changed.

Run from the worktree with:

```sh
dotnet build
ASPNETCORE_ENVIRONMENT=Development /tmp/mizan-dotnet/dotnet bin/Debug/net10.0/Mizan.dll --urls http://127.0.0.1:5115
```

Manual acceptance remains with the user: inspect Share / Classification and date spacing, filter to an empty company, open/cancel Add activity, inspect both Nile Delta Foods versions, open a current correction, and submit invalid income and liquid asset amounts on desktop and a narrow viewport. No implementation blockers remain. Real persistence and screening are outside this task.
