-- sql/04_analysis/02_concentration.sql
-- Business question 2 (Edge): how concentrated is net profit in the best trade type, and what would
-- results look like without it? Also: what share comes from the top 10% of trades?
-- Tests the resume claim "nearly all net profit came from one setup" (Data conflict 5).
-- Skills: CTEs (WITH) building the answer step by step, NTILE window function.
-- Live accounts only. Top type is ranked by R (the public unit). Shares can exceed 100% when the
-- other types lose money in total.

WITH live AS (                                   -- step 1: live trades with their type label
    SELECT f.net_pnl, f.r_proxy, tt.trade_type_label
    FROM mart.fact_trade AS f
    JOIN mart.dim_account    AS a  ON a.account_key     = f.account_key
    JOIN mart.dim_trade_type AS tt ON tt.trade_type_key = f.trade_type_key
    WHERE NOT a.is_demo
),
totals AS (                                      -- step 2: overall totals
    SELECT COUNT(*) AS trades, SUM(net_pnl) AS net_pnl, SUM(r_proxy) AS net_r
    FROM live
),
by_type AS (                                     -- step 3: totals per trade type
    SELECT trade_type_label, COUNT(*) AS trades, SUM(net_pnl) AS net_pnl, SUM(r_proxy) AS net_r
    FROM live
    GROUP BY trade_type_label
),
top_type AS (                                    -- step 4: the single best type by R
    SELECT * FROM by_type ORDER BY net_r DESC LIMIT 1
),
deciles AS (                                     -- step 5: split trades into 10 equal groups, best R first
    SELECT r_proxy, net_pnl, NTILE(10) OVER (ORDER BY r_proxy DESC) AS decile
    FROM live
)
SELECT
    t.trade_type_label                                         AS top_type,
    t.trades                                                   AS top_type_trades,
    ROUND(100.0 * t.trades / tot.trades, 1)                    AS top_type_pct_of_trades,
    ROUND(t.net_r, 2)                                          AS top_type_net_r,
    ROUND(100.0 * t.net_r / tot.net_r, 1)                      AS top_type_share_of_net_r_pct,
    ROUND(100.0 * t.net_pnl / tot.net_pnl, 1)                  AS top_type_share_of_net_pnl_pct,
    ROUND(tot.net_r - t.net_r, 2)                              AS net_r_without_top_type,
    ROUND(100.0 * (SELECT SUM(r_proxy) FROM deciles WHERE decile = 1) / tot.net_r, 1)
                                                               AS top_10pct_trades_share_of_net_r_pct,
    ROUND(tot.net_r, 2)                                        AS total_net_r,
    ROUND(tot.net_pnl - t.net_pnl, 2)                          AS net_pnl_without_top_type_private
FROM top_type AS t
CROSS JOIN totals AS tot;
