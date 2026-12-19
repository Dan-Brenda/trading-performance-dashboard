-- sql/05_checks/04_powerbi_measure_checks.sql
-- SQL versions of the Power BI measures, so each DAX result can be checked against SQL (live accounts).
-- Definitions follow 04_METRICS_AND_MEASURES.md. Dollar results are private.

-- Check P1: outcome ratios, expectancy, costs and hold time
SELECT
    ROUND(AVG(net_pnl) FILTER (WHERE outcome = 'Win'), 2)                         AS avg_win,
    ROUND(AVG(net_pnl) FILTER (WHERE outcome = 'Loss'), 2)                        AS avg_loss,
    ROUND(AVG(net_pnl) FILTER (WHERE outcome = 'Win')
          / ABS(AVG(net_pnl) FILTER (WHERE outcome = 'Loss')), 2)                 AS payoff_ratio,
    ROUND(SUM(net_pnl) FILTER (WHERE outcome = 'Win')
          / ABS(SUM(net_pnl) FILTER (WHERE outcome = 'Loss')), 2)                 AS profit_factor,
    ROUND(SUM(net_pnl) / COUNT(*), 2)                                             AS expectancy,
    ROUND(SUM(r_proxy) / COUNT(*), 3)                                             AS expectancy_r,
    ROUND(100.0 * SUM(fees) / SUM(gross_pnl), 1)                                  AS fees_pct_of_gross,
    ROUND(100.0 * SUM(fees) / SUM(gross_pnl) FILTER (WHERE outcome = 'Win'), 1)   AS fees_pct_of_winning_gross,
    ROUND(AVG(hold_minutes), 1)                                                   AS avg_hold_min,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY hold_minutes))::numeric, 1) AS median_hold_min
FROM mart.fact_trade AS f
JOIN mart.dim_account AS a ON a.account_key = f.account_key
WHERE NOT a.is_demo;
