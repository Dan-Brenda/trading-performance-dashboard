-- sql/03_mart/08_daily_curve.sql
-- Mart: DailyCurve. One row per trading day, all LIVE accounts combined, in R.
-- Feeds the drawdown chart on the Risk page. Computing a running peak in DAX for every day on a chart is
-- slow, so the curve is built here once with window functions (same logic as 04_analysis/05_drawdown.sql).
-- Fixed to live accounts: the account slicer does not change it (the page says so).

CREATE OR REPLACE VIEW mart.daily_curve AS
WITH daily AS (                                     -- 1. one row per trading day
    SELECT f.entry_date AS trade_date, COUNT(*) AS trades, SUM(f.r_proxy) AS net_r
    FROM mart.fact_trade AS f
    JOIN mart.dim_account AS a ON a.account_key = f.account_key
    WHERE NOT a.is_demo
    GROUP BY f.entry_date
),
curve AS (                                          -- 2. running total
    SELECT *, SUM(net_r) OVER (ORDER BY trade_date) AS cumulative_r
    FROM daily
)
SELECT                                              -- 3. running peak (from 0) and drawdown below it
    trade_date,
    trades,
    net_r,
    cumulative_r,
    GREATEST(MAX(cumulative_r) OVER (ORDER BY trade_date), 0)                AS running_peak_r,
    cumulative_r - GREATEST(MAX(cumulative_r) OVER (ORDER BY trade_date), 0) AS drawdown_r
FROM curve;
