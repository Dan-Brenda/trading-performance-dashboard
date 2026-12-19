-- sql/04_analysis/06_timing.sql
-- Business question 3 (Timing): which times of day and days of the week perform best and worst?
-- Skills: JOIN to two dimensions, UNION ALL to stack two summaries, HAVING to drop groups too small to judge.
-- WHERE filters rows before grouping; HAVING filters groups after (here: at least 10 trades).
-- Live accounts only, by ET entry time and entry date (Decision 13). Public unit is R.

WITH live AS (
    SELECT f.*, b.bucket_label, d.weekday_name, d.weekday_num   -- f.* already holds time_bucket_key
    FROM mart.fact_trade AS f
    JOIN mart.dim_account     AS a ON a.account_key     = f.account_key
    JOIN mart.dim_time_bucket AS b ON b.time_bucket_key = f.time_bucket_key
    JOIN mart.dim_date        AS d ON d.calendar_date   = f.entry_date
    WHERE NOT a.is_demo
)
SELECT 'Time of day' AS grouping, bucket_label AS label, time_bucket_key AS sort_order,
       COUNT(*)                                                          AS trades,
       ROUND(100.0 * COUNT(*) FILTER (WHERE outcome = 'Win')
             / NULLIF(COUNT(*) FILTER (WHERE outcome IN ('Win', 'Loss')), 0), 1) AS win_rate_pct,
       ROUND(SUM(r_proxy), 2)                                            AS net_r,
       ROUND(SUM(r_proxy) / COUNT(*), 3)                                 AS expectancy_r
FROM live
GROUP BY bucket_label, time_bucket_key
HAVING COUNT(*) >= 10                    -- groups with under 10 trades are left out
UNION ALL
SELECT 'Weekday', weekday_name, weekday_num,
       COUNT(*),
       ROUND(100.0 * COUNT(*) FILTER (WHERE outcome = 'Win')
             / NULLIF(COUNT(*) FILTER (WHERE outcome IN ('Win', 'Loss')), 0), 1),
       ROUND(SUM(r_proxy), 2),
       ROUND(SUM(r_proxy) / COUNT(*), 3)
FROM live
GROUP BY weekday_name, weekday_num
HAVING COUNT(*) >= 10
ORDER BY grouping, sort_order;
