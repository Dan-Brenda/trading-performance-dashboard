# Cleaning Log

Source: TTP hub export `ttp_all_trades_raw.csv` (one closed trade per row, times in UTC).
All cleaning is done in SQL views (`sql/02_staging/`); the raw table is never changed. Rows are
flagged, not deleted, so every rule's count can be reproduced with `sql/05_checks/01_staging_checks.sql`.
Dollar amounts are not shown here (real dollars stay private; public views use R units).

## Row counts

| Step | Rule | Rows before | Rows affected | Rows after | Handling |
|---|---|---|---|---|---|
| Load | Raw export loaded as text | 2,564 | | 2,564 | 25 accounts, 2,564 distinct trade IDs |
| 1 | Types, names, Long/Short | 2,564 | 0 failed | 2,564 | Buy = Long, Sell = Short; 0 unmapped sides |
| 2 | Time zone | 2,564 | 2,564 converted | 2,564 | UTC to America/New_York, daylight saving handled |
| 5 | Exact or possible duplicates | 2,564 | 0 | 2,564 | Same account, symbol, times, size and P&L under another ID: none |
| 6 | Open or incomplete trades | 2,564 | 0 | 2,564 | None found |
| 7 | Account aliases | 25 accounts | 25 | 25 | Account A to Account Y, numbered by first trade |
| 8 | Practice accounts | 2,564 | 142 (4 accounts) | 2,422 live | Kept, flagged is_demo; default view is live only |
| 11 | Zero-exit records | 2,422 | 6 | **2,416 live trades** | Exit price 0 and P&L 0; excluded from the trade count |
| 9 | TTP-flagged (invalid) trades | 2,416 | 170 | 2,416 | Kept in all metrics; Validated Net P&L excludes them (Decision 7) |
| 10 | Broken times (close before open) | 2,416 | 5 | 2,416 | Kept in P&L; hold time and held overnight left blank |
| 3 | P&L vs prices check | 2,416 | 24 differ by over $0.01 | 2,416 | All explained (below); TTP's P&L kept as the source of truth |
| 4 | Outcome | 2,416 | | 2,416 | 1,060 wins, 1,293 losses, 63 scratches (absolute net P&L under $1.00) |

## Why 24 trades' P&L doesn't match the prices

| Pattern | Live trades | Explanation |
|---|---|---|
| Price rounding | 16 | Averaged prices rounded to 5 decimals in the export; every gap is under shares x 0.00001 |
| Split pair | 2 | One position split into two rows; the two gaps cancel |
| Account reset | 6 | Same symbols as the 6 zero-exit records; P&L shares + zero-exit shares = recorded shares on all 6 |

The 4 practice accounts add 8 more price-rounding gaps.

## Derived columns (checked against the earlier analysis file, all 2,564 rows)

| Column | Rule | Agreement |
|---|---|---|
| session | Entry time ET: premarket 4:00, open_30m 9:30, regular 10:00, afterhours 16:00 to 20:00 (start included) | 2,564 of 2,564 |
| held_overnight | Exit date later than entry date (ET); blank for broken-time trades | 2,559 of 2,559 with valid times |
| era | Entry date cutoffs 2024-02-24, 2025-02-01, 2025-11-19 | 2,564 of 2,564 |
| r_proxy | Net P&L / absolute average losing trade of the same account | 2,564 of 2,564 |

## Reconciliation

Live validated net P&L matches TTP's hub dashboards to the cent for all 21 live accounts and in total
(`sql/05_checks/02_reconciliation.sql`).
