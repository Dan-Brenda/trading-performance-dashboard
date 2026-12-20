# Trading Performance Dashboard (SQL + Power BI)

A PostgreSQL and Power BI review of 2,416 of my own prop-firm trades: where the results came from, when they happened, what they cost, and how much of it holds up under checks.

![Overview page](images/overview.png)

**[PDF of the full report](images/report.pdf)** · [Findings](docs/findings.md) · [Cleaning log](docs/cleaning_log.md) · [DAX measures](powerbi/measures.md)

## Key findings

All results are in R (see [What R means](#what-r-means)). Live accounts, July 2023 to November 2026.

| # | Business question | Answer |
|---|---|---|
| 1 | What were the overall results, and how did they change? | +182.06 R over 2,416 trades; 20 of 36 months with trades were positive. Cumulative R has stayed below its November 2025 peak since then. |
| 2 | Where does the edge come from? | One trade type (After-hours, Short, Overnight: 180 trades, 7.5% of all trades) produced +255.68 R, 140% of the net result. Every other type combined: -73.62 R. |
| 3 | When do results happen? | After-hours entries: +205.34 R on 332 trades. Entries from 9:30 to 4 PM: about -48 R combined on 1,834 trades. |
| 4 | How does holding time affect results? | Every hold under 2 hours lost money (1,537 trades, about -272 R). Holds of 2 to 24 hours: +385.56 R. |
| 5 | How deep were the drawdowns? | Largest drawdown: -92.71 R (all live accounts combined, closed trades), from November 2025, not yet recovered. |
| 6 | What do costs take? | Fees took 31% of gross profit (dollar-weighted). Stocks priced $20 and over lost money even before fees. |
| 7 | How consistent are the results? | 56% of account-days were green; average green day +2.88 R vs average red day -3.03 R. |

**Does it hold up?** ([sql/04_analysis/10_robustness.sql](sql/04_analysis/10_robustness.sql))
- Without the 170 trades the prop firm flagged: +116.38 R.
- R rescaled two other ways (each account's median loss, or only the losses before each trade): net R stays positive and the top trade type stays above 100% of it (135% and 107%).
- The top trade type was positive in all four periods. Since November 2025 it had only 13 trades, while the other types lost 66.02 R.
- t-statistic of average R per trade: 5.97 for the top type (above the roughly 3.0 needed after allowing for picking it from 18 types), 1.99 for all trades (borderline), -0.94 for all other trades (not distinguishable from zero).

## What R means

R is a trade's net P&L divided by the absolute value of the average losing trade in the same account. The accounts range from small to very large, so dollar totals can't be combined fairly; R puts every account on one scale. It is a proxy: planned risk per trade was not recorded, and each account's average loss uses its full history.

**Dollar amounts stay private.** Real dollars are used only in the local database and in private reconciliation checks. Nothing in this repo or the report shows them.

## Data scope

| | |
|---|---|
| Source | Trade The Pool (TTP) hub export, one closed trade per row |
| Raw records | 2,564 (25 accounts) |
| Live trades analyzed | **2,416** in **21 live accounts** |
| Set aside | 142 practice-account trades (kept, hidden by default); 6 zero-exit reset records |
| Dates | July 26, 2023 to November 20, 2026 (entry dates, US Eastern) |
| Outcomes | 1,060 wins, 1,293 losses, 63 scratches (absolute net P&L under $1.00) |
| Privacy | Accounts appear only as aliases (Account A to Account Y); no account IDs |

Every cleaning rule and its row count: [docs/cleaning_log.md](docs/cleaning_log.md).

## How the data flows

```
raw CSV  ->  raw (text tables)  ->  staging (type, flag, label; nothing deleted)  ->  mart (star schema)  ->  Power BI
                                                                                       |
                                                                     checks and reconciliation to the firm's records
```

- **Raw:** the export loaded as text, never changed.
- **Staging:** types, time zone, account aliases, and a flag for every problem (practice accounts, zero-exit records, broken times, P&L mismatches). Rows are flagged, not deleted, so every rule's count can be reproduced.
- **Mart:** a star schema. `fact_trade` (one row per closed trade) and `fact_daily` (one row per account per day), with date, account, trade type, symbol and time-bucket dimensions, plus `daily_curve` for the combined drawdown.
- **Checks:** row counts, no orphan keys, totals that add back, every Power BI measure matched to SQL, and live validated net P&L matched to the firm's dashboards **to the cent for all 21 live accounts**.

| Folder | What it holds |
|---|---|
| `sql/01_raw/` | Create the raw tables and load the CSV |
| `sql/02_staging/` | Cleaning views, one step per file, run in order |
| `sql/03_mart/` | Fact and dimension views for Power BI |
| `sql/04_analysis/` | One query per business question, plus the robustness checks |
| `sql/05_checks/` | Data-quality and reconciliation checks |
| `powerbi/` | The report as a Power BI project (`.pbip`) and every DAX measure in `measures.md` |
| `docs/` | Findings and the cleaning log |
| `images/` | Page screenshots and the PDF of the report |

## Report pages

**Overview:** total result, trend and monthly results.
![Overview](images/overview.png)

**Edge:** which trade types produced the result.
![Edge](images/edge.png)

**Timing:** entry time, weekday and holding time.
![Timing](images/timing.png)

**Risk and Costs:** drawdown, distribution of results, worst trades and fees.
![Risk and Costs](images/risk-costs.png)

**About:** data, cleaning, definitions, robustness checks and caveats.
![About](images/about.png)

## How to run it

The raw data is not public. With a TTP hub export in the same format:

1. Install **PostgreSQL 14 or later** and create a database named `trading_dashboard`.
2. Run the SQL folders in order, and the files inside each folder in number order:
   1. `sql/01_raw/` (creates the raw tables; set the CSV path in its load lines)
   2. `sql/02_staging/` (01 to 06)
   3. `sql/03_mart/` (01 to 08)
   4. `sql/05_checks/` to confirm counts and totals
   5. `sql/04_analysis/` for the answers behind each finding
3. Open `powerbi/trading_performance.pbip` in **Power BI Desktop**. It connects to `localhost:5432`, database `trading_dashboard`. Click **Refresh**.

## Tools

PostgreSQL (views, CTEs, window functions), Power BI Desktop, DAX, Git and GitHub. The report is saved as a Power BI project (PBIP), so every page and measure is a reviewable text file.

## How this was built

I set the business questions, the cleaning rules and every analysis decision, and logged each one with its reason. I used Claude (an AI assistant) to draft the SQL and DAX, and to review the work. I ran every step myself and reconciled the results: SQL totals against the firm's records, and every Power BI measure against SQL. An independent review of the finished report led to the robustness checks above.

## Disclaimer
This dashboard reviews my own past trading results for analysis practice. It is not investment advice and does not recommend any security, strategy or trade. Past results do not predict future results.
