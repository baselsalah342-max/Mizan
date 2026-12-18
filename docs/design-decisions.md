# Frontend inventory and decisions (FE-00)

## Post-Polish Investor Dashboard

The final Figma's Investor Dashboard includes portfolio metrics, a performance chart, screening summary, and a watchlist. Its frame could not be rendered locally, so spacing and responsive placement are assumptions based on extracted layer names. The page uses shared fictional holdings and cost basis; its trend is explicitly illustrative and its stock list is not a saved watchlist. Wallet credits are separate from portfolio value.

## Post-Polish Landing

The final Figma contains a separate Landing frame with the hero and two Explore Mizan themes. Its text and layer names were extracted from the `.fig`, but the frame could not be rendered locally, so exact spacing, placement, and responsive behavior are visual assumptions. The implementation places the existing fictional screening example beside the hero and account links in the hero; it omits the frame's artwork as requested. Its watchlist copy is adapted because the app has no watchlist. Public account links remain available in Production, while workspace previews remain Development-only.

## Admin Analytics

The final Figma adds Admin Analytics beyond the older 22-screen inventory. This overview is explicitly assigned for the demo; it uses available fictional fixtures and labels any illustrative metrics.

## Add Funds preview scope

The newer `.design/Mizan-Final.fig` adds Wallet flows beyond the older 22-screen inventory. Bank transfer uses built-in receipt samples and simulated extraction before funding review; no file is uploaded or parsed. Funding confirmation and outcomes update a single fictional transaction in the development session. The design illustrates alternate outcomes in History; the implemented History shows only the transaction's current outcome.

The approved reference is `.design/UI_UX.pdf` (27 pages). Pages 1–5 are foundations; pages 6–27 are the 22 approved screens. There was no existing application, schema, screen map or token file. Target: net10.0, installed SDK 10.0.114.

The PDF contains inconsistent fictional totals: the portfolio list says 100% compliant while its detail includes an under-review holding; dashboard attention rows show Cairo Logistics under review while stock and scholar results show non-compliant. Use centralized fictional fixtures and computed portfolio totals; Cairo Logistics is non-compliant. Preserve the approved screen structure and record these fixture corrections rather than duplicating contradictory states.

Risk is optional; public registration is investor-only. Scholar mutation controls and Admin oversight are separate. Demo routes, on GET and POST, are unavailable outside Development. No production authentication or persistence is implemented.

## Screen map

6 Login; 7 Register; 8 Welcome; 9 Investor dashboard; 10 Stock details; 11 Portfolios; 12 Portfolio details; 13 Add transaction modal; 14 Alerts; 15 Reports; 16 Review queue; 17 Stock screener; 18 Result and ruling; 19 Manual screening; 20 Activities; 21 Statements; 22 Add statement; 23 Scholar standards; 24 Users; 25 Admin standards; 26 Companies and sectors; 27 Stocks and prices.

FE-11 reconciliation: stock, activity and review fixtures are shared across workspaces. The generic foundation ratios are replaced with the approved CLOG ratios (21%, 6.5%, 1.8%, 74.2%) and the queue's LXTL debt (33.5%) and AMBK/MBRW income (81%/64%). MBRW is included as the eighth listed sample stock. AMBK uses the screener price EGP 36.10 and sector Banks; GZCM uses Building materials. AMBK debt/deposit and MBRW debt ratios are additional explicitly fictional measurements so the displayed rule counts match the screener. Portfolio totals are recalculated from these shared quotes. The incomplete NDFD activities gain 26% dairy so the breakdown totals 100%; detailed CLOG activities follow page 18. Manual statement metadata is derived from the statement list.
## Automatic screening and alert retention

The earlier design calls for screening after statement entry and for a 30-day dismissed-alert window. The integrated app screens eligible listings transactionally on a save or correction for the latest statement period. Existing stored quotes, supplied metrics, active rules and the current activity breakdown are the inputs. Missing inputs produce a visible skip reason. Historical statement edits preserve current results.

Dismissal and archival are separate timestamps. The retention job checks at startup and hourly, with an investor-scoped catch-up on Alerts. The upgrade preserves legacy archive timestamps and starts retention at upgrade time for older dismissed records without a known dismissal time. Live market data and Wallet remain deferred.
