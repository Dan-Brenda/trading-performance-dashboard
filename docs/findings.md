# Findings

Answers to the seven business questions, each reproducible from a query in `sql/04_analysis/`.

**Scope:** 2,416 closed trades in 21 live prop-firm accounts (Trade The Pool), July 2023 to November 2026.
**Unit:** R, a trade's net P&L divided by the average losing trade of its own account. R puts accounts of very
different sizes on one scale; it is a proxy, not planned risk per trade, and uses each account's full history.
Dollar amounts are kept private. Trades are dated by entry date (ET). Win rate excludes scratch trades
(absolute net P&L under $1.00). Total net result: **+182.06 R**.

**Read these together:** after-hours entries, longer holds and the after-hours overnight short are three views
of the same edge. Many of the same trades appear in all three.

## 1. Overall: net results and how they changed
- 20 of 36 months with trades were positive.
- Results stayed below zero through 2023, then climbed steadily from February 2024 to January 2025.
- Best months: September and October 2024 (+44.92 R and +39.59 R).

## 2. Edge: one trade type produced more than all of the net result
- **After-hours, Short, Overnight: 180 trades (7.5% of all trades), 77.5% win rate, +255.68 R, which is 140% of
  the total net result.** In dollar terms it was 115% of net profit.
- Every other trade type combined: **-73.62 R**.
- The finding holds in both swing and day accounts, across 14 accounts, and grows stronger when trades the
  prop firm flagged as invalid are removed (209% of validated net R).
- The top 10% of trades produced 486% of net R.

## 3. Timing: after-hours entries carried the results
- After-hours entries: 332 trades, +205.34 R.
- Entries during regular hours (9:30 to 16:00): 1,834 trades, about -48 R combined. The first 30 minutes were
  the weakest slot (465 trades, -30.96 R).
- Every weekday was positive; Thursday led (+106.41 R), spread across many trades rather than a few outliers.

## 4. Holding: short holds lost, longer holds paid
- Every hold under 2 hours lost money: 1,537 trades, about -272 R.
- Holds of 2 to 24 hours: +385.56 R (60.8% win rate). Holds of 1 to 3 days: +85.63 R (71.7%).
- Median hold: winners 119 minutes, losers 40 minutes.

## 5. Risk: the largest drawdown is the most recent period
- Largest drawdown (all live accounts combined, closed trades): **-92.71 R**, 37% of the peak, from November 2025
  to October 2026, and not yet recovered. It began as the account program changed (November 2025).
- The biggest winners and the biggest losers come from the same place: after-hours shorts.

## 6. Costs: fees decided whether most trades made money
- Fees took 31% of gross profit overall (9% of winning trades' gross). Both are dollar-weighted, so larger accounts weigh more.
- Outside the top trade type, trades were profitable before fees, but fees came to 188% of that gross profit
  and turned it into a loss. For the top type, fees were 10% of gross.
- Stocks priced $20 and over lost money even before fees; stocks under $5 produced more than the total net result.

## 7. Consistency: slightly more green days, results driven by a few big days
- 56% of trading days were green (56% of account-days).
- Best day +19.97 R, worst day -17.66 R; average green day +2.88 R vs average red day -3.03 R.
- The 10 best days produced 70% of net R.

## 8. Robustness (added after an independent review)
Queries: `sql/04_analysis/10_robustness.sql`. Results reported as they came out.
- **Flagged trades:** the 170 trades the prop firm flagged added +65.68 R. Without them, net R is +116.38 R.
- **R scale:** R uses each account's average loss over its full history, which is a hindsight scale. Rescaled with
  each account's median loss, net R is +338.81 and the top type is 135% of it; rescaled with only the losses
  before each trade (40 early trades drop out), net R is +365.30 and the top type is 107% of it. In both, every
  other trade type combined stays negative. The values differ in size because the scales differ; the signs and
  shares are the comparison.
- **Over time:** the top type was positive in all four periods (+1.96, +164.95, +79.51 and +9.26 R), with most of
  its result in February 2024 to January 2025. Since November 2025 it had only 13 trades, while all other trades
  lost 66.02 R, so the losses in this period came from the other types. From February 2024 to January 2025 the other
  trades were positive too (+59.17 R).
- **Chance:** t-statistic of average R per trade (mean divided by its standard error): 1.99 for all 2,416 trades,
  which is borderline; 5.97 for the top type, well above the roughly 3.0 needed even after allowing for it being
  picked from 18 types; -0.94 for all other trades, which is not distinguishable from zero. Trade results are
  heavy-tailed and not fully independent, so these are a rough guide.
- **Profit factor in R** (winning R / |losing R|): 1.14 overall, 4.10 for the top type. Dashboard profit factor
  uses R from 2026-12-20; the dollar figure (1.25) stays in the private checks.

*This is a review of my own past trading for analysis practice. It is not investment advice and does not
recommend any security, strategy or trade. Past results do not predict future results.*
