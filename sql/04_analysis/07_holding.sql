-- sql/04_analysis/07_holding.sql
-- Business question 4 (Holding): how does hold time relate to results?
-- Skills: CASE bucketing (with a sort column), GROUP BY, PERCENTILE_CONT for the median.
-- Live accounts only. Broken-time trades have no hold time (rule 10) and get their own bucket.
-- Split by account type because overnight holds are normal in swing accounts (Data conflict 8).

WITH live AS (
    SELECT
        f.*, a.account_type,
        CASE                                                    -- checked top to bottom; first match wins
            WHEN f.hold_minutes IS NULL  THEN 'Unknown (broken time)'
            WHEN f.hold_minutes < 1      THEN 'Under 1 min'
            WHEN f.hold_minutes < 5      THEN '1 to 5 min'
            WHEN f.hold_minutes < 30     THEN '5 to 30 min'
            WHEN f.hold_minutes < 120    THEN '30 min to 2 hours'
            WHEN f.hold_minutes < 1440   THEN '2 to 24 hours'
            WHEN f.hold_minutes < 4320   THEN '1 to 3 days'
            ELSE '3 days or more'
        END AS hold_bucket,
        CASE
            WHEN f.hold_minutes IS NULL  THEN 9
            WHEN f.hold_minutes < 1      THEN 1
            WHEN f.hold_minutes < 5      THEN 2
            WHEN f.hold_minutes < 30     THEN 3
            WHEN f.hold_minutes < 120    THEN 4
            WHEN f.hold_minutes < 1440   THEN 5
            WHEN f.hold_minutes < 4320   THEN 6
            ELSE 7
        END AS hold_sort
    FROM mart.fact_trade AS f
    JOIN mart.dim_account AS a ON a.account_key = f.account_key
    WHERE NOT a.is_demo
)
SELECT
    hold_bucket,
    COUNT(*)                                                         AS trades,
    COUNT(*) FILTER (WHERE account_type = 'swing')                   AS swing_trades,
    ROUND(100.0 * COUNT(*) FILTER (WHERE outcome = 'Win')
          / NULLIF(COUNT(*) FILTER (WHERE outcome IN ('Win', 'Loss')), 0), 1) AS win_rate_pct,
    ROUND(SUM(r_proxy), 2)                                           AS net_r,
    ROUND(SUM(r_proxy) FILTER (WHERE account_type = 'day'), 2)       AS net_r_day_accounts,
    ROUND(SUM(r_proxy) FILTER (WHERE account_type = 'swing'), 2)     AS net_r_swing_accounts,
    ROUND(SUM(r_proxy) / COUNT(*), 3)                                AS expectancy_r
FROM live
GROUP BY hold_bucket, hold_sort
ORDER BY hold_sort;

-- Median hold time of wins vs losses (averages get skewed by multi-day holds)
SELECT
    outcome,
    COUNT(*)                                                         AS trades,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY hold_minutes))::numeric, 1) AS median_hold_min,
    ROUND(AVG(hold_minutes), 1)                                      AS avg_hold_min
FROM mart.fact_trade AS f
JOIN mart.dim_account AS a ON a.account_key = f.account_key
WHERE NOT a.is_demo
  AND f.hold_minutes IS NOT NULL
GROUP BY outcome
ORDER BY outcome;
