-- sql/04_analysis/05_drawdown.sql
-- Business question 5 (Risk): what is the largest drawdown, and how long did recovery take?
-- All live accounts combined, in R (the only unit that can combine $5k and $1M accounts, Decision 2).
-- Skills: CTE chain, window running total SUM() OVER, running peak MAX() OVER, drawdown = cumulative - peak.
-- Drawdown here is measured on closed trades by entry date (Decision 13), not intraday account equity.

WITH daily AS (                        -- 1. one row per trading day, all live accounts summed
    SELECT f.entry_date AS trade_date, SUM(f.r_proxy) AS net_r
    FROM mart.fact_trade AS f
    JOIN mart.dim_account AS a ON a.account_key = f.account_key
    WHERE NOT a.is_demo
    GROUP BY f.entry_date
),
curve AS (                             -- 2. running total, then running peak (starting at 0) and drawdown
    SELECT
        trade_date,
        net_r,
        SUM(net_r) OVER (ORDER BY trade_date)                          AS cum_r      -- everything up to this day
    FROM daily
),
dd AS (
    SELECT
        trade_date, net_r, cum_r,
        GREATEST(MAX(cum_r) OVER (ORDER BY trade_date), 0)             AS peak_r,    -- highest point so far
        cum_r - GREATEST(MAX(cum_r) OVER (ORDER BY trade_date), 0)     AS drawdown_r -- 0 at a new high, else negative
    FROM curve
),
trough AS (                            -- 3. the deepest point
    SELECT * FROM dd ORDER BY drawdown_r ASC, trade_date LIMIT 1
),
peak_day AS (                          -- 4. the last day at that peak before the trough
    SELECT MAX(d.trade_date) AS peak_date
    FROM dd AS d, trough AS t
    WHERE d.trade_date <= t.trade_date AND d.cum_r = t.peak_r
),
recovery AS (                          -- 5. the first day back at or above that peak
    SELECT MIN(d.trade_date) AS recovery_date
    FROM dd AS d, trough AS t
    WHERE d.trade_date > t.trade_date AND d.cum_r >= t.peak_r
)
SELECT
    ROUND(t.drawdown_r, 2)                                             AS max_drawdown_r,
    ROUND(t.peak_r, 2)                                                 AS peak_r_before,
    p.peak_date,
    t.trade_date                                                       AS trough_date,
    COALESCE(r.recovery_date::text, 'Not yet recovered')               AS recovery_date,
    (SELECT COUNT(*) FROM dd AS d
      WHERE d.trade_date > t.trade_date
        AND d.trade_date <= r.recovery_date)                           AS recovery_trading_days,
    (SELECT ROUND(cum_r, 2) FROM dd ORDER BY trade_date DESC LIMIT 1) AS final_cum_r,   -- must equal total net R
    (SELECT COUNT(*) FROM dd)                                         AS trading_days
FROM trough AS t
CROSS JOIN peak_day AS p
CROSS JOIN recovery AS r;
