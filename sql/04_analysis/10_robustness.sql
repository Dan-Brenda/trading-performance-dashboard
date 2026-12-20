-- sql/04_analysis/10_robustness.sql
-- Phase 6 robustness checks, written after an independent review. Each query answers one reviewer question.
-- Live accounts only. Results are reported as they come out, whichever way (accuracy rules).
-- Skills: window frames, ordered-set aggregate (PERCENTILE_CONT), STDDEV, CTE chains, UNION ALL.
--
-- Run each query on its own (highlight it, then F5 in pgAdmin) and paste the results back.


-- Q1. How much of the result comes from the 170 trades the firm flagged? (reviewer #1)
--     Net R with and without them. Flagged trades stay in every dashboard figure (Decision 7).
SELECT
    COUNT(*)                                               AS live_trades,
    COUNT(*) FILTER (WHERE NOT f.is_valid)                 AS flagged_trades,
    ROUND(SUM(f.r_proxy), 2)                               AS net_r_all,
    ROUND(SUM(f.r_proxy) FILTER (WHERE NOT f.is_valid), 2) AS net_r_flagged,
    ROUND(SUM(f.r_proxy) FILTER (WHERE f.is_valid), 2)     AS net_r_validated
FROM mart.fact_trade AS f
JOIN mart.dim_account AS a ON a.account_key = f.account_key
WHERE NOT a.is_demo;


-- Q2. Does the result depend on how R is scaled? (reviewer #3)
--     Three versions of R for every live trade:
--       1_full_mean : the dashboard's R (each account's average loss over its full history)
--       2_median    : each account's median loss over its full history (less pulled by big losses)
--       3_past_mean : average of the account's losses BEFORE this trade only (no hindsight);
--                     blank until the account has had a loss, so those early trades drop out
--     The scales differ in size, so compare signs and shares across methods, not raw R values.
WITH live AS (
    SELECT
        f.trade_key, f.account_key, f.entry_date, f.net_pnl, f.r_proxy,
        (tt.session = 'afterhours' AND tt.side = 'Short' AND tt.held_overnight) AS is_top
    FROM mart.fact_trade AS f
    JOIN mart.dim_account    AS a  ON a.account_key     = f.account_key
    JOIN mart.dim_trade_type AS tt ON tt.trade_type_key = f.trade_type_key
    WHERE NOT a.is_demo
),
acct_median AS (                        -- one median loss per account (ordered-set aggregate)
    SELECT account_key,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY net_pnl) AS median_loss
    FROM live
    WHERE net_pnl < 0
    GROUP BY account_key
),
scaled AS (
    SELECT
        l.*,
        l.net_pnl / NULLIF(ABS(m.median_loss), 0)                              AS r_median,
        -- The window frame stops one row BEFORE this trade, so only earlier losses count
        l.net_pnl / NULLIF(ABS(AVG(l.net_pnl) FILTER (WHERE l.net_pnl < 0) OVER (
                        PARTITION BY l.account_key ORDER BY l.trade_key
                        ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING)), 0)  AS r_past
    FROM live AS l
    LEFT JOIN acct_median AS m ON m.account_key = l.account_key
),
long_form AS (                          -- stack the three methods so one GROUP BY covers all of them
              SELECT '1_full_mean' AS method, is_top, entry_date, r_proxy  AS r FROM scaled
    UNION ALL SELECT '2_median',              is_top, entry_date, r_median      FROM scaled
    UNION ALL SELECT '3_past_mean',           is_top, entry_date, r_past        FROM scaled
),
daily AS (                              -- net R per day, per method
    SELECT method, entry_date, SUM(r) AS day_r
    FROM long_form
    WHERE r IS NOT NULL
    GROUP BY method, entry_date
),
running AS (                            -- running total by date
    SELECT method, entry_date,
           SUM(day_r) OVER (PARTITION BY method ORDER BY entry_date
                            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cum_r
    FROM daily
),
peaks AS (                              -- distance below the running peak each day (peak starts at 0)
    SELECT method,
           cum_r - GREATEST(MAX(cum_r) OVER (PARTITION BY method ORDER BY entry_date
                            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 0) AS dd
    FROM running
),
dd AS (                                 -- the deepest point per method
    SELECT method, MIN(dd) AS max_drawdown_r FROM peaks GROUP BY method
)
SELECT
    s.method,
    COUNT(s.r)                                                   AS trades_with_r,
    ROUND(SUM(s.r)::numeric, 2)                                  AS net_r,
    ROUND(SUM(s.r) FILTER (WHERE s.is_top)::numeric, 2)          AS top_type_r,
    ROUND(SUM(s.r) FILTER (WHERE NOT s.is_top)::numeric, 2)      AS rest_r,
    ROUND((100 * SUM(s.r) FILTER (WHERE s.is_top) / SUM(s.r))::numeric, 1) AS top_share_pct,
    ROUND(AVG(s.r)::numeric, 3)                                  AS avg_r_per_trade,
    ROUND(dd.max_drawdown_r::numeric, 2)                         AS max_drawdown_r,
    ROUND((-100 * dd.max_drawdown_r / NULLIF(SUM(s.r), 0))::numeric, 1)  AS drawdown_pct_of_net
FROM long_form AS s
JOIN dd ON dd.method = s.method
GROUP BY s.method, dd.max_drawdown_r
ORDER BY s.method;


-- Q3. Did the top trade type keep working over time? (reviewer #4)
--     Net R by era (era cutoffs from Phase 2, held in mart.dim_date), top type vs all other trades.
SELECT
    d.era,
    d.era_label,
    COUNT(*) FILTER (WHERE x.is_top)                                     AS top_trades,
    ROUND(100.0 * COUNT(*) FILTER (WHERE x.is_top AND x.outcome = 'Win')
          / NULLIF(COUNT(*) FILTER (WHERE x.is_top AND x.outcome IN ('Win', 'Loss')), 0), 1) AS top_win_rate_pct,
    ROUND(SUM(x.r_proxy) FILTER (WHERE x.is_top), 2)                     AS top_net_r,
    COUNT(*) FILTER (WHERE NOT x.is_top)                                 AS rest_trades,
    ROUND(SUM(x.r_proxy) FILTER (WHERE NOT x.is_top), 2)                 AS rest_net_r,
    ROUND(SUM(x.r_proxy), 2)                                             AS era_net_r
FROM (
    SELECT f.entry_date, f.r_proxy, f.outcome,
           (tt.session = 'afterhours' AND tt.side = 'Short' AND tt.held_overnight) AS is_top
    FROM mart.fact_trade AS f
    JOIN mart.dim_account    AS a  ON a.account_key     = f.account_key
    JOIN mart.dim_trade_type AS tt ON tt.trade_type_key = f.trade_type_key
    WHERE NOT a.is_demo
) AS x
JOIN mart.dim_date AS d ON d.calendar_date = x.entry_date
GROUP BY d.era, d.era_label
ORDER BY d.era;


-- Q4. Is the average result per trade distinguishable from zero? (reviewer #4)
--     t = mean / (standard deviation / square root of n). Roughly, |t| above 2 is unlikely to be chance.
--     Caveat: trade results are heavy-tailed and not fully independent, so treat t as a rough guide.
SELECT
    COALESCE(grp, '1_all_trades')                          AS grp,
    COUNT(*)                                               AS trades,
    ROUND(AVG(r_proxy), 3)                                 AS avg_r,
    ROUND(STDDEV_SAMP(r_proxy), 3)                         AS sd_r,
    ROUND(AVG(r_proxy) / (STDDEV_SAMP(r_proxy) / SQRT(COUNT(*)::numeric)), 2) AS t_stat
FROM (
    SELECT f.r_proxy,
           CASE WHEN tt.session = 'afterhours' AND tt.side = 'Short' AND tt.held_overnight
                THEN '2_top_type' ELSE '3_all_other' END AS grp
    FROM mart.fact_trade AS f
    JOIN mart.dim_account    AS a  ON a.account_key     = f.account_key
    JOIN mart.dim_trade_type AS tt ON tt.trade_type_key = f.trade_type_key
    WHERE NOT a.is_demo
) AS x
GROUP BY ROLLUP (grp)                    -- ROLLUP adds the all-trades row
ORDER BY 1;


-- Q5. Profit factor in R (reviewer #2, definition change). Winning R / |losing R|; scratches left out,
--     same as the dollar version. This is the check figure for the new Power BI measure.
SELECT
    COALESCE(tt.trade_type_label, 'All live trades')                    AS trade_type,
    COUNT(*)                                                             AS trades,
    ROUND(SUM(f.r_proxy) FILTER (WHERE f.outcome = 'Win')
          / NULLIF(ABS(SUM(f.r_proxy) FILTER (WHERE f.outcome = 'Loss')), 0), 2) AS profit_factor_r,
    ROUND(SUM(f.net_pnl) FILTER (WHERE f.outcome = 'Win')
          / NULLIF(ABS(SUM(f.net_pnl) FILTER (WHERE f.outcome = 'Loss')), 0), 2) AS profit_factor_dollars
FROM mart.fact_trade AS f
JOIN mart.dim_account    AS a  ON a.account_key     = f.account_key
JOIN mart.dim_trade_type AS tt ON tt.trade_type_key = f.trade_type_key
WHERE NOT a.is_demo
GROUP BY ROLLUP (tt.trade_type_label)
ORDER BY (tt.trade_type_label IS NOT NULL), SUM(f.r_proxy) DESC;
