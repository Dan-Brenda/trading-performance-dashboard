-- sql/04_analysis/04_monthly_results.sql
-- Business question 1 (Overall): what are net results after fees, and how have they changed month to month?
-- Skills: JOIN to the date dimension, GROUP BY month, LAG window function for month-over-month change.
-- Live accounts only; trades dated by entry date (Decision 13). Public unit is R.

WITH monthly AS (
    SELECT
        d.year_month,
        COUNT(*)                                             AS trades,
        COUNT(*) FILTER (WHERE f.outcome = 'Win')            AS wins,
        COUNT(*) FILTER (WHERE f.outcome = 'Loss')           AS losses,
        SUM(f.r_proxy)                                       AS net_r,
        SUM(f.fees)                                          AS fees_private,
        SUM(f.net_pnl)                                       AS net_pnl_private
    FROM mart.fact_trade AS f
    JOIN mart.dim_account AS a ON a.account_key   = f.account_key
    JOIN mart.dim_date    AS d ON d.calendar_date = f.entry_date
    WHERE NOT a.is_demo
    GROUP BY d.year_month
)
SELECT
    year_month,
    trades,
    ROUND(100.0 * wins / NULLIF(wins + losses, 0), 1)        AS win_rate_pct,
    ROUND(net_r, 2)                                          AS net_r,
    -- LAG looks one row back (the previous month with trades) in month order
    ROUND(net_r - LAG(net_r) OVER (ORDER BY year_month), 2)  AS net_r_change_vs_prior_month,
    ROUND(SUM(net_r) OVER (ORDER BY year_month), 2)          AS cumulative_net_r,
    ROUND(net_pnl_private, 2)                                AS net_pnl_private
FROM monthly
ORDER BY year_month;
