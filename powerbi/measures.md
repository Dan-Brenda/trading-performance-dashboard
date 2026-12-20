# DAX Measures

All measures live in the `_Measures` table. Each was checked against the SQL result before use
(`sql/05_checks/04_powerbi_measure_checks.sql`). Public visuals use R (net P&L divided by the account's average losing trade).

## Base

| Measure | DAX | What it does |
|---|---|---|
| Trades | `COUNTROWS ( FactTrade )` | Closed trades in the current filter |
| Gross P&L | `SUM ( FactTrade[gross_pnl] )` | Profit before fees |
| Fees | `SUM ( FactTrade[fees] )` | All fees, positive |
| Net P&L | `SUM ( FactTrade[net_pnl] )` | Profit after fees, including trades the firm flagged |
| Validated Net P&L | `CALCULATE ( [Net P&L], FactTrade[is_valid] = TRUE () )` | Net P&L of trades the firm counts as valid |
| Net R | `SUM ( FactTrade[r_proxy] )` | Net result in R, the public unit |

## Outcomes

| Measure | DAX | What it does |
|---|---|---|
| Wins | `CALCULATE ( [Trades], FactTrade[outcome] = "Win" )` | Net P&L of $1.00 or more |
| Losses | `CALCULATE ( [Trades], FactTrade[outcome] = "Loss" )` | Net P&L of -$1.00 or worse |
| Scratches | `CALCULATE ( [Trades], FactTrade[outcome] = "Scratch" )` | Absolute net P&L under $1.00 |
| Win Rate | `DIVIDE ( [Wins] + 0, [Wins] + [Losses] )` | Excludes scratches; `+ 0` makes a group with losses but no wins show 0% instead of blank |
| Avg Win | `DIVIDE ( CALCULATE ( [Net P&L], FactTrade[outcome] = "Win" ), [Wins] )` | Average winning trade |
| Avg Loss | `DIVIDE ( CALCULATE ( [Net P&L], FactTrade[outcome] = "Loss" ), [Losses] )` | Average losing trade (negative) |
| Payoff Ratio | `DIVIDE ( [Avg Win], ABS ( [Avg Loss] ) )` | Size of the average win vs the average loss |
| Profit Factor | `DIVIDE ( CALCULATE ( [Net R], FactTrade[outcome] = "Win" ), ABS ( CALCULATE ( [Net R], FactTrade[outcome] = "Loss" ) ) )` | Winning R / losing R; above 1.0 is profitable (1.14 for all live trades) |
| Profit Factor ($) | `DIVIDE ( CALCULATE ( [Net P&L], FactTrade[outcome] = "Win" ), ABS ( CALCULATE ( [Net P&L], FactTrade[outcome] = "Loss" ) ) )` | Dollar version, kept only for the private reconciliation page |
| Expectancy | `DIVIDE ( [Net P&L], [Trades] )` | Average result per trade after fees |
| Expectancy R | `DIVIDE ( [Net R], [Trades] )` | Average R per trade |

## Costs and holding

| Measure | DAX | What it does |
|---|---|---|
| Fees % of Gross | `DIVIDE ( [Fees], [Gross P&L] )` | Share of pre-fee profit paid in fees (meaningful only when gross is positive) |
| Fees % of Winning Gross | `DIVIDE ( [Fees], CALCULATE ( [Gross P&L], FactTrade[outcome] = "Win" ) )` | Fees against winning trades' gross |
| Avg Hold (min) | `AVERAGE ( FactTrade[hold_minutes] )` | Blank hold times (broken-time trades) are ignored |
| Median Hold (min) | `MEDIAN ( FactTrade[hold_minutes] )` | Not skewed by multi-day holds |

## Time and risk

```dax
Cumulative Net R =
VAR MaxDate = MAX ( DimDate[calendar_date] )          -- last date in the current filter
RETURN
    CALCULATE ( [Net R], FILTER ( ALL ( DimDate ), DimDate[calendar_date] <= MaxDate ) )
    -- ALL removes the date filter; FILTER puts back every date up to MaxDate: a running total
```

`Cumulative Net P&L` is the same with `[Net P&L]`.

```dax
Net R Prior Month = CALCULATE ( [Net R], DATEADD ( DimDate[calendar_date], -1, MONTH ) )

Net R MoM Change =
IF ( NOT ISBLANK ( [Net R] ) && NOT ISBLANK ( [Net R Prior Month] ), [Net R] - [Net R Prior Month] )
-- Compared with the calendar month before; blank when either month had no trades
-- (SQL's LAG compares with the previous month that had trades; they differ only after a gap)

Green Day % = DIVIDE ( CALCULATE ( COUNTROWS ( FactDaily ), FactDaily[is_green_day] = TRUE () ), COUNTROWS ( FactDaily ) )
-- Share of account-days (one row per account per day) with positive net P&L

Best Day R  = MAXX ( VALUES ( DimDate[calendar_date] ), [Net R] )   -- loop over dates, keep the highest
Worst Day R = MINX ( VALUES ( DimDate[calendar_date] ), [Net R] )   -- loop over dates, keep the lowest
```

```dax
Max Drawdown R =
VAR Dates =                                     -- 1. one row per date with trades, and its net R
    FILTER ( ADDCOLUMNS ( VALUES ( DimDate[calendar_date] ), "@net", [Net R] ), NOT ISBLANK ( [@net] ) )
VAR WithCum =                                   -- 2. running total up to each date
    ADDCOLUMNS ( Dates, "@cum",
        VAR d = DimDate[calendar_date]
        RETURN SUMX ( FILTER ( Dates, DimDate[calendar_date] <= d ), [@net] ) )
VAR WithDD =                                    -- 3. running peak (starting at 0) and drawdown from it
    ADDCOLUMNS ( WithCum, "@dd",
        VAR d = DimDate[calendar_date]
        VAR Peak = MAX ( 0, MAXX ( FILTER ( WithCum, DimDate[calendar_date] <= d ), [@cum] ) )
        RETURN [@cum] - Peak )
RETURN
    MINX ( WithDD, [@dd] )                      -- 4. the deepest point
```

Same logic as `sql/04_analysis/05_drawdown.sql`; both return the same value. Measured on closed trades
by entry date across the selected accounts, not intraday equity.

## Concentration

```dax
Top Type Net R = MAXX ( VALUES ( DimTradeType[trade_type_label] ), [Net R] )   -- best trade type in view

Top Type Name =
MAXX ( TOPN ( 1, VALUES ( DimTradeType[trade_type_label] ), [Net R], DESC ), DimTradeType[trade_type_label] )

Top Type Share = DIVIDE ( [Top Type Net R], [Net R] )   -- can exceed 100% when the other types lose money

Net R Without Top Type = [Net R] - [Top Type Net R]     -- the "what if" card
```

## Added while building the report pages (Phase 5)

```dax
Top Type Trades =
VAR TopType = TOPN ( 1, VALUES ( DimTradeType[trade_type_label] ), [Net R], DESC )   -- best type in view
RETURN CALCULATE ( [Trades], TopType )                                               -- the table works as a filter
Top Type % of Trades = DIVIDE ( [Top Type Trades], [Trades] )
Top Type Win Rate    = same pattern as Top Type Trades, with [Win Rate]

Fees Share of Gross = IF ( [Gross P&L] > 0, [Fees % of Gross] )   -- blank when gross is not positive (a share of a loss means nothing)
Sample Note         = IF ( [Trades] > 0 && [Trades] < 20, "Small sample" )   -- design rule 6

Avg Green Day R = AVERAGEX ( FILTER ( VALUES ( DimDate[calendar_date] ), [Net R] > 0 ), [Net R] )
Avg Red Day R   = AVERAGEX ( FILTER ( VALUES ( DimDate[calendar_date] ), [Net R] < 0 ), [Net R] )
```

Worst-trades table. Ranks each trade against every trade the slicers allow. `ALLSELECTED ()` with no
argument drops the table's own row filters (date, account, trade type) but keeps the slicers. A first
version used `ALLSELECTED ( FactTrade[trade_key] )`, which only dropped the trade column, so every
trade ranked 1 within its own row.

```dax
Worst Rank =
VAR ThisR = CALCULATE ( SUM ( FactTrade[r_proxy] ) )               -- this trade's R
VAR InView = CALCULATETABLE ( FactTrade, ALLSELECTED () )          -- every trade the slicers allow
RETURN
    IF ( HASONEVALUE ( FactTrade[trade_key] ),
         COUNTROWS ( FILTER ( InView, FactTrade[r_proxy] < ThisR ) ) + 1 )   -- trades worse than this one, plus 1

Worst 10 R        = VAR rk = [Worst Rank] RETURN IF ( NOT ISBLANK ( rk ) && rk <= 10, [Net R] )
Worst 10 Rank     = VAR rk = [Worst Rank] RETURN IF ( NOT ISBLANK ( rk ) && rk <= 10, rk )
Worst 10 Hold (h) = VAR rk = [Worst Rank] RETURN IF ( NOT ISBLANK ( rk ) && rk <= 10, DIVIDE ( AVERAGE ( FactTrade[hold_minutes] ), 60 ) )
-- Blank outside the worst 10, so the table hides every other row
```

R histogram bins (calculated column on FactTrade): half-R bins, capped at -5 and +5.

```dax
r_bin = MAX ( -5, MIN ( 5, INT ( FactTrade[r_proxy] * 2 ) / 2 ) )
```

About page. Fixed to live accounts, whatever the slicers say (the About page has no slicers).

```dax
Live Trades      = CALCULATE ( [Trades], DimAccount[account_status] = "Live" )
Live Accounts    = CALCULATE ( DISTINCTCOUNT ( FactTrade[account_key] ), DimAccount[account_status] = "Live" )
First Trade Date = CALCULATE ( MIN ( FactTrade[entry_date] ), DimAccount[account_status] = "Live" )
Last Trade Date  = CALCULATE ( MAX ( FactTrade[entry_date] ), DimAccount[account_status] = "Live" )
```

`DailyCurve` (from `mart.daily_curve`) holds the all-live-accounts drawdown by day for the Risk and Costs
chart: one combined curve, so the account filter does not change it. Its max drawdown matches the
Max Drawdown R measure (-92.71 R).
