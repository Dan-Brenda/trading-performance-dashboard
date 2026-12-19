-- sql/04_analysis/01_results_by_trade_type.sql
-- Business question 2 (Edge): which trade types make money?
-- Skills: JOIN (fact to two dimensions), GROUP BY summary, FILTER for conditional counts.
-- Live accounts only. Public unit is R (Decision 2); net_pnl_private is for reconciliation, never published.
-- Win rate excludes scratches (04_METRICS_AND_MEASURES.md).

SELECT
    tt.trade_type_label,
    COUNT(*)                                                   AS trades,
    COUNT(*) FILTER (WHERE f.outcome = 'Win')                  AS wins,
    COUNT(*) FILTER (WHERE f.outcome = 'Loss')                 AS losses,
    ROUND(100.0 * COUNT(*) FILTER (WHERE f.outcome = 'Win')
          / NULLIF(COUNT(*) FILTER (WHERE f.outcome IN ('Win', 'Loss')), 0), 1)   AS win_rate_pct,
    ROUND(SUM(f.r_proxy), 2)                                   AS net_r,
    ROUND(SUM(f.r_proxy) / COUNT(*), 3)                        AS expectancy_r,      -- average R per trade
    ROUND(SUM(f.net_pnl), 2)                                   AS net_pnl_private
FROM mart.fact_trade AS f
JOIN mart.dim_account    AS a  ON a.account_key     = f.account_key      -- to filter live accounts
JOIN mart.dim_trade_type AS tt ON tt.trade_type_key = f.trade_type_key   -- to label each trade's type
WHERE NOT a.is_demo                                            -- WHERE filters rows before grouping
GROUP BY tt.trade_type_label, tt.session_sort, tt.side, tt.hold_label
ORDER BY net_r DESC;
