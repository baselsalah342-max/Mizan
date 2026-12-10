# DB-00B schema contract

`database/schema.sql` translates all 21 entities and R1–R39 relationships in the latest available logical ERD. The expected repository source was absent at inventory. The lead copied `../er-dr/phase4/sharia_logical_erd.drawio` (modified 25 November 2026) to ignored `.design/sharia_logical_erd.drawio`. SHA-256: `c7fc7b26a3ccb353770daa8afe0e29881b8c3ba46bf44e6e6ff7f7bef8db06a5`. The conceptual diagram supports the logical model; the logical attributes and relationships take precedence. No modeled table or field is omitted.

Run the script once inside an empty database selected by the client. It creates tables in dependency order in one transaction. It does not create/drop databases, change the selected database, seed data, or connect Razor Pages.

## Physical choices

- Keys are `int IDENTITY(1,1)`; fixtures may use `IDENTITY_INSERT` for reproducible identifiers. Keys and foreign keys retain ERD snake_case names. Reserved table names are `dbo.[User]` and `dbo.[Transaction]`.
- Financial amounts, quantities, metrics and thresholds use `decimal(19,4)`. Revenue shares use `decimal(9,4)` and percentages from 0 to 100; a value of 3 means 3%. Other metrics have a nonnegative check, without a blanket percentage limit, because raw EGP statement values share the metric table. No floating-point or `money` types.
- Dates use `date`; timestamps use UTC `datetime2(0)`. Explicit seed dates provide reproducibility; default creation times use `SYSUTCDATETIME()`.
- Unicode text supports names and justifications. Role values are `Investor`, `Sharia Analyst`, `Admin`; account states `Active`, `Suspended`; optional investor risk `Low`, `Medium`, `High`. Scholar is the UI label for `Sharia Analyst`.
- Screening outcomes, cached stock status and ruling decisions use `Compliant`, `Non-compliant`, `Under review`. A ruling stores its resulting decision, while the UI's confirm/override/review action is translated by the write procedure. Alert state remains `open`, `handled`, `dismissed`; archiving is independent and uses `archived_at`. Transactions use `BUY`/`SELL`; activity classification uses `Permitted`, `Doubtful`, `Prohibited`.
- The approved rule form's “at most” / “at least” maps to `<=` / `>=`. The schema also permits `<`, `>`, `=` for configurable ERD rules. Standard version labels are strings; statement and activity versions are positive integers.
- `report_type` uses the approved UI values `Compliance summary` and `Stock detail`; `filter_parameters` records content options as readable text. Exactly one portfolio/stock/company target is enforced by CHECK regardless of type.
- All relationships use ordinary restrictive deletes. Existing financial history and links must be preserved; there is no cascade-delete behavior. No triggers, computed authorization, or speculative framework are introduced.

## Constraints and write responsibilities

The ERD's unique email, ticker, company/sector/activity/metric names, standard name/version, holding portfolio/stock, statement metric, evaluation result/rule, activity version, and result/activity pairs have UNIQUE constraints. Statement company/period/version is additionally unique to prevent ambiguous correction versions. Result/standard and rule/standard candidate keys provide the ERD's two composite evaluation FKs. A candidate key on holding/context ensures every transaction's holding, portfolio and stock agree. A candidate key on quote/context ensures the selected screening quote belongs to the screened stock.

Positive transaction quantities/prices, nonnegative holding/metric/threshold values, valid status domains, nonempty required names, at least 20 characters of ruling justification and sensible archival/handled times have CHECK constraints. A zero holding has `closed_at`; a positive holding has no closure timestamp. A merged company/sector cannot merge into itself and must be inactive. A MANUAL result requires a triggering user; AUTO has no triggering user.

Cross-row business rules stay in focused writes and validation, as the ERD's notes require: portfolio owners are investors; ruling/rule authors and statement submitters are scholars; requester/recipient ownership; no overselling; holding weighted-average cost and quantity reconciliation; company/period/version correction consistency; result statement company; linked activity company/standard/version; activity-share totals; rule measurements and outcomes; latest-result stock cache; latest-ruling override; alert context; and preservation of immutable published history. Ordinary FKs and CHECKs cannot express all these rules without adding fields or triggers. Raw direct DML is not an application authorization boundary.

The agreed write policy rejects every BUY of a stock currently `Non-compliant`, including additions to an existing holding. SELL remains allowed, and `Under review` can be bought. The completed frontend preview currently validates quantity/price/overselling without this BUY restriction. This backend decision follows the ERD's “block new non-compliant additions” note; the frontend remains unchanged because SQL integration is a separate task.

The six raw financial figures on the statement form are stored as metric rows. The ERD lacks shares outstanding or another market-capitalization denominator, so market-cap ratios are explicit fictional supplied metrics in Phase 1, not a claim to calculate a real screening ratio from the six figures and one quote.

## Verification

The lead reviewed and successfully executed the exact draft against a newly created empty `Mizan` database on SQL Server 2025, engine `17.0.5065.9`. Inspection confirmed 21 empty tables, 21 primary keys, 40 foreign keys, 44 CHECK constraints and 17 UNIQUE constraints. `DBCC CHECKCONSTRAINTS` and `DBCC CHECKDB` were clean. Static comparison independently confirmed all 21 ERD entities are present; `git diff --check` passed. The schema names, keys and types are now frozen for downstream seed and query work. Data consistency and rejected-write tests belong to DB-03 and are recorded by the lead in the final backend handoff.
