# DB-01 — Fictional seed and stable cases

`database/seed.sql` runs once after `schema.sql` in a freshly created empty database. It uses fixed IDs assigned in insert order, fixed dates through 7 December 2026 and deterministic loops. All contact addresses use the reserved `.example` domain. Password hashes are deliberately unusable placeholders. The data is separate from the frontend's abbreviated in-memory fixtures.

## Actual row counts

| Table | Rows | Classification |
| --- | ---: | --- |
| User | 44 | Major |
| Company | 40 | Major |
| Stock | 40 | Major |
| Portfolio | 41 | Major |
| Portfolio_Holding | 43 | Major |
| Transaction | 129 | Major |
| Price_Quote | 80 | Major |
| Financial_Statement | 45 | Major |
| Financial_Metric | 450 | Major |
| Compliance_Result | 80 | Major |
| Rule_Evaluation | 320 | Major |
| Ruling | 67 | Major |
| Company_Activity | 120 | Major |
| Compliance_Result_Activity | 120 | Major |
| Alert | 42 | Major |
| Report | 40 | Major |
| Sector | 6 | Reference |
| Business_Activity | 3 | Reference |
| Compliance_Standard | 2 | Reference |
| Compliance_Rule | 8 | Reference |
| Metric_Definition | 10 | Reference |

All 21 modeled tables contain data. Each of the 16 agreed major tables exceeds or meets 40 rows. The reference counts represent a small classroom domain rather than invented duplicate standards.

## Stable cases

- Users 1–40 are active Investors; 41 and 42 are active Sharia Analysts; 43 is active Admin; 44 is a suspended Investor. Risk is absent for every fourth Investor and all staff. Every user has an unusable hash placeholder.
- Portfolio IDs 1–40 belong to Investors with the same ID. Investor 1 also owns empty portfolio 41. Portfolio 2 is a cross-owner rejection target when acting as Investor 1.
- Stocks 1, 2 and 3 are `NDFD`, `CLOG` and `LXTL`, with Compliant, Non-compliant and Under review status respectively. IDs 4–40 use fictional `MZN` tickers. Across all 40 stocks there are 14 Compliant, 13 Non-compliant and 13 Under review.
- Holdings 1–40 have matching portfolio and stock IDs. Investor 1 also has holding 41 for stock 2 and holding 42 for stock 3. Holding 43 is a closed position in stock 4. Each open holding has quantity 15 and average cost 11: BUY 10 at 10 on 1 September, BUY 10 at 12 on 5 September, then SELL 5 at 15 on 10 September. The closed holding sells all 20; quantity and average cost reset to zero, and its transaction history remains.
- All purchases follow the historical August result and precede December downgrades. No seeded BUY occurred while the latest then-known status was Non-compliant. Existing downgraded holdings remain available for SELL tests.
- Statements 1–40 are company-matched version 1 for period end 30 June, submitted 5 July. Statements 41–45 correct companies 1–5 on 2 December; original versions are archived at that date. The corrected raw revenue changes, while the supplied ratios remain stable.
- Result IDs 1–40 are historical standard-1 screenings on 1 August, using statement and quote IDs matching the stock ID. All four old rules pass; a scholar retained Under review for stock IDs congruent to 1 modulo 3. Other old statuses are Compliant. All 40 old results have rulings.
- Latest result IDs 41–80 correspond to stock ID plus 40, screened 5 December against active standard 2, corrected statements where applicable and quote IDs 41–80 dated 4 December. Even stock IDs use MANUAL with scholar 42; odd stock IDs use AUTO without a user. Current Compliant and Non-compliant outcomes have 27 confirming rulings. The 13 latest Under review results have no ruling and populate the review queue. Total rulings: 67.
- Investor 1 has open alert IDs 1, 41 and 42. Overall alert states are 16 open, 13 handled and 13 dismissed. Alerts represent actual transitions from historical effective status to current status. Dismissed alerts are recent and have no archive timestamp; no scheduler is simulated.
- Reports cycle through exactly one owned portfolio, stock or company scope. Both supported report types occur; the content option is the canonical `Summary only`. Rows are metadata and do not claim a generated report file.
- Sector 6 is inactive and merged into sector 1; company memberships use active sectors. No company or sector history is deleted.

## Metrics and activity versions

Metric IDs 1–6 are `Total assets`, `Total debt`, `Cash and interest deposits`, `Liquid assets`, `Total revenue`, and `Non-compliant income`, all in EGP. IDs 7–10 are `Debt ratio`, `Deposit ratio`, `Income ratio`, and `Liquidity ratio`, all in percent. Every statement has all ten rows. Raw figures obey the statement form's cross-field limits.

Both standards are named `Mizan Sample`. Version `2025` is inactive and version `2026` is active. Rules 1–4 belong to standard 1 and deliberately use illustrative thresholds of 100; rules 5–8 belong to standard 2 with limits 33, 33, 5 and 70. Every comparison uses `<=`. These are invented classroom policies, not real AAOIFI or investment guidance. The older lenient version lets the same immutable supplied measurements pass historically; current debt/income measurements fail for Non-compliant companies.

Ratio measurements are supplied fictional inputs. The schema lacks a market-cap denominator; the seed does not claim to derive ratios from live price data. Rule evaluations copy the exact metric in the selected immutable statement and record the matching comparison outcome.

Each company/standard activity snapshot uses shared version 1 and totals exactly 100%. Standard 1 has one permitted legacy activity of 100%. Standard 2 has core production at 80% and ancillary services at 20%, classified Permitted, Prohibited or Doubtful according to the latest outcome. Snapshot links preserve the exact company and standard used by each result. Prohibited activity and failed ratios produce Non-compliant; doubtful activity produces Under review despite passing financial ratios.

## Actual checks

The frozen schema and seed were executed successfully on a fresh `MizanSeedCheck` database. After aligning report content with the query contract, the final seed was executed on another fresh database, `MizanSeedRepeatCheck`. Both runs produced the counts above. The lead's current `database/verify.sql` passed on the second database, including every major-table minimum, report scopes and ownership, roles, statement correction/version consistency, screening inputs/dates, rule measurements/comparisons, latest rulings/status, 100% activity snapshots, alert ownership, transaction quantities and weighted cost replay. `DBCC CHECKCONSTRAINTS` and `DBCC CHECKDB` reported no violations or corruption.

Additional seed-only checks confirmed complete 100% company snapshots, the raw financial relationships and that every historical BUY had a prior allowed screening status. Re-running the final seed against the populated database was rejected with SQL error 51000 before any insertion. A second verification confirmed the dataset remained valid.

Commands used from the integration repository (the final schema and wrapper were already there):

```bash
./scripts/sql.sh master /tmp/mizan-seed-repeat-create.sql
./scripts/sql.sh MizanSeedRepeatCheck database/schema.sql
./scripts/sql.sh MizanSeedRepeatCheck /tmp/mizan-db-seed/database/seed.sql
./scripts/sql.sh MizanSeedRepeatCheck database/verify.sql
./scripts/sql.sh MizanSeedRepeatCheck /tmp/mizan-seed-extra-check.sql
# Expected failure: already populated, SQL error 51000.
./scripts/sql.sh MizanSeedRepeatCheck /tmp/mizan-db-seed/database/seed.sql
./scripts/sql.sh MizanSeedRepeatCheck database/verify.sql
```

The temporary creation script checked that `MizanSeedRepeatCheck` did not exist before issuing `CREATE DATABASE`. The lead owns final application-query testing, backup and restore; this seed task did not mutate the pristine `Mizan` database or create the submission backup.

Discussion point: historical results retain their statement, standard, rule measurements, quote and activity links. A later correction or stricter standard creates a new result rather than changing what an earlier screening meant.
