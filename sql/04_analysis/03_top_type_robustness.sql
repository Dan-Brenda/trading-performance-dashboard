-- sql/04_analysis/03_top_type_robustness.sql
-- Does the top trade type's result hold up? Two tests:
--   1. Is it concentrated in swing accounts (where overnight holds are normal, Data conflict 8)?
--   2. Does it still produce more than all net profit using only trades TTP counts as valid (Decision 7)?
-- Skills: CTE with a flag column, many FILTER aggregates in one row.
-- Live accounts only. Public detail on this group stays high level (Decision 10): counts, shares, win rate.

WITH live AS (
    SELECT
        f.net_pnl, f.r_proxy, f.is_valid, f.outcome, a.account_type, f.account_key,
        (tt.session = 'afterhours' AND tt.side = 'Short' AND tt.held_overnight) AS is_top   -- the top type
    FROM mart.fact_trade AS f
    JOIN mart.dim_account    AS a  ON a.account_key     = f.account_key
    JOIN mart.dim_trade_type AS tt ON tt.trade_type_key = f.trade_type_key
    WHERE NOT a.is_demo
)
SELECT
    -- Test 1: where the top type's trades and R come from
    COUNT(*) FILTER (WHERE is_top)                                        AS top_trades,
    COUNT(*) FILTER (WHERE is_top AND account_type = 'swing')             AS top_trades_swing,
    COUNT(*) FILTER (WHERE is_top AND account_type = 'day')               AS top_trades_day,
    ROUND(SUM(r_proxy) FILTER (WHERE is_top AND account_type = 'swing'), 2) AS top_net_r_swing,
    ROUND(SUM(r_proxy) FILTER (WHERE is_top AND account_type = 'day'), 2)   AS top_net_r_day,
    COUNT(DISTINCT account_key) FILTER (WHERE is_top)                     AS top_accounts,

    -- Test 2: share of net, all trades vs validated only
    COUNT(*) FILTER (WHERE is_top AND NOT is_valid)                       AS top_flagged_trades,
    ROUND(100.0 * SUM(r_proxy) FILTER (WHERE is_top)
                / SUM(r_proxy), 1)                                        AS top_share_net_r_pct,
    ROUND(100.0 * SUM(r_proxy) FILTER (WHERE is_top AND is_valid)
                / SUM(r_proxy) FILTER (WHERE is_valid), 1)                AS top_share_validated_net_r_pct,
    ROUND(100.0 * SUM(net_pnl) FILTER (WHERE is_top)
                / SUM(net_pnl), 1)                                        AS top_share_net_pnl_pct,
    ROUND(100.0 * SUM(net_pnl) FILTER (WHERE is_top AND is_valid)
                / SUM(net_pnl) FILTER (WHERE is_valid), 1)                AS top_share_validated_net_pnl_pct,
    ROUND(SUM(r_proxy) FILTER (WHERE NOT is_top AND is_valid), 2)         AS rest_validated_net_r
FROM live;
