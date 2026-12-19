-- sql/04_analysis/09_costs_consistency.sql
-- Business question 6 (Costs): how much do fees take from gross profit; does it differ by trade type or price?
-- Business question 7 (Consistency): what share of days are green, and how lopsided are the best and worst days?
-- Skills: UNION ALL of two groupings, GROUP BY ROLLUP for a total row, CTE over FactDaily.
-- Live accounts only. Fee shares are ratios (safe to publish); dollar columns are private.

-- Query A: costs. Fees as a share of gross profit (gross = net + fees, before fees).
WITH live AS (
    SELECT
        f.*,
        CASE WHEN tt.session = 'afterhours' AND tt.side = 'Short' AND tt.held_overnight
             THEN 'Top type (After-hours, Short, Overnight)' ELSE 'All other types' END AS type_group
    FROM mart.fact_trade AS f
    JOIN mart.dim_account    AS a  ON a.account_key     = f.account_key
    JOIN mart.dim_trade_type AS tt ON tt.trade_type_key = f.trade_type_key
    WHERE NOT a.is_demo
)
SELECT
    'Price bucket'                                                             AS grouping,
    COALESCE(price_bucket, 'All trades')                                       AS label,   -- ROLLUP's total row has NULL here
    COUNT(*)                                                                   AS trades,
    ROUND(100.0 * SUM(fees) / NULLIF(SUM(gross_pnl), 0), 1)                    AS fees_pct_of_gross,
    ROUND(100.0 * SUM(fees) / NULLIF(SUM(gross_pnl) FILTER (WHERE outcome = 'Win'), 0), 1)
                                                                               AS fees_pct_of_winning_gross,
    ROUND(SUM(gross_pnl), 2)                                                   AS gross_private,
    ROUND(SUM(fees), 2)                                                        AS fees_private,
    ROUND(SUM(net_pnl), 2)                                                     AS net_private
FROM live
GROUP BY ROLLUP (price_bucket)                    -- one row per bucket, plus a total row
UNION ALL
SELECT
    'Trade type', type_group, COUNT(*),
    ROUND(100.0 * SUM(fees) / NULLIF(SUM(gross_pnl), 0), 1),
    ROUND(100.0 * SUM(fees) / NULLIF(SUM(gross_pnl) FILTER (WHERE outcome = 'Win'), 0), 1),
    ROUND(SUM(gross_pnl), 2), ROUND(SUM(fees), 2), ROUND(SUM(net_pnl), 2)
FROM live
GROUP BY type_group
ORDER BY grouping, label;

-- Query B: consistency, from FactDaily.
-- Green day % uses account-days (one row per account per day, as in FactDaily and Power BI);
-- the calendar-day version (all live accounts summed per date) is shown beside it.
WITH acct_days AS (
    SELECT fd.*
    FROM mart.fact_daily AS fd
    JOIN mart.dim_account AS a ON a.account_key = fd.account_key
    WHERE NOT a.is_demo
),
days AS (
    SELECT trade_date, SUM(net_pnl) AS net_pnl, SUM(net_r) AS net_r
    FROM acct_days
    GROUP BY trade_date
)
SELECT
    (SELECT COUNT(*) FROM acct_days)                                           AS account_days,
    (SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE is_green_day) / COUNT(*), 1)
       FROM acct_days)                                                         AS green_account_day_pct,
    COUNT(*)                                                                   AS calendar_days,
    ROUND(100.0 * COUNT(*) FILTER (WHERE net_pnl > 0) / COUNT(*), 1)           AS green_calendar_day_pct,
    ROUND(MAX(net_r), 2)                                                       AS best_day_r,
    (SELECT trade_date FROM days ORDER BY net_r DESC LIMIT 1)                  AS best_day,
    ROUND(MIN(net_r), 2)                                                       AS worst_day_r,
    (SELECT trade_date FROM days ORDER BY net_r ASC LIMIT 1)                   AS worst_day,
    ROUND(100.0 * (SELECT SUM(net_r) FROM (SELECT net_r FROM days ORDER BY net_r DESC LIMIT 10) AS t)
          / SUM(net_r), 1)                                                     AS best_10_days_share_of_net_r_pct,
    ROUND(AVG(net_r) FILTER (WHERE net_r > 0), 2)                              AS avg_green_day_r,
    ROUND(AVG(net_r) FILTER (WHERE net_r < 0), 2)                              AS avg_red_day_r
FROM days;
