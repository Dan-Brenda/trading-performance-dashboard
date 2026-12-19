-- sql/04_analysis/08_best_worst_trades.sql
-- Business question 5 (Risk): what do the worst trades have in common? (Best trades shown for contrast.)
-- Skills: RANK() window function, joins to four dimensions.
-- RANK gives tied trades the same rank; ROW_NUMBER would break ties arbitrarily.
-- Live accounts only. Public unit is R; net_pnl_private is never published.

WITH live AS (
    SELECT
        f.entry_date, a.account_alias, a.account_type, s.symbol,
        tt.trade_type_label, b.bucket_label,
        f.hold_minutes, f.r_proxy, f.net_pnl, f.is_valid,
        RANK() OVER (ORDER BY f.r_proxy DESC) AS best_rank,    -- 1 = biggest winner in R
        RANK() OVER (ORDER BY f.r_proxy ASC)  AS worst_rank    -- 1 = biggest loser in R
    FROM mart.fact_trade AS f
    JOIN mart.dim_account     AS a  ON a.account_key     = f.account_key
    JOIN mart.dim_symbol      AS s  ON s.symbol_key      = f.symbol_key
    JOIN mart.dim_trade_type  AS tt ON tt.trade_type_key = f.trade_type_key
    JOIN mart.dim_time_bucket AS b  ON b.time_bucket_key = f.time_bucket_key
    WHERE NOT a.is_demo
)
SELECT
    CASE WHEN best_rank <= 10 THEN 'Best 10' ELSE 'Worst 10' END   AS list,
    CASE WHEN best_rank <= 10 THEN best_rank ELSE worst_rank END   AS rank,
    entry_date, account_alias, account_type, symbol,
    trade_type_label, bucket_label,
    ROUND(hold_minutes / 60.0, 1)                                  AS hold_hours,
    ROUND(r_proxy, 2)                                              AS r,
    ROUND(net_pnl, 2)                                              AS net_pnl_private,
    is_valid
FROM live
WHERE best_rank <= 10 OR worst_rank <= 10
ORDER BY list, rank;
