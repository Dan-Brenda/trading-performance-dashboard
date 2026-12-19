-- sql/05_checks/03_mart_checks.sql
-- Checks on the mart views. Dollar expectations are in expected_values_private.md (not committed).

-- Check M1 (dimensions): row counts
-- Expect: 1461 dates (2023-01-01 to 2026-12-31), 16 time buckets, 30 trade types
-- Result 2026-12-19: pass; 818 symbols
SELECT
    (SELECT COUNT(*) FROM mart.dim_date)           AS dates,
    (SELECT MIN(calendar_date) FROM mart.dim_date) AS first_date,
    (SELECT MAX(calendar_date) FROM mart.dim_date) AS last_date,
    (SELECT COUNT(*) FROM mart.dim_time_bucket)    AS time_buckets,
    (SELECT COUNT(*) FROM mart.dim_trade_type)     AS trade_types,
    (SELECT COUNT(*) FROM mart.dim_symbol)         AS symbols;

-- Check M2 (fact_trade): row counts, no orphan keys, totals equal staging, session agrees with time bucket
-- Expect: 2558 rows, 2416 live, every missing_* = 0, both *_matches = true, session_mismatch = 0
-- Result 2026-12-19: pass. 2558 rows, 2416 live, 0 missing keys, 0 outside hours, 0 session mismatches, both totals match
WITH f AS (
    SELECT f.*, a.is_demo, tt.session AS type_session, b.session AS bucket_session
    FROM mart.fact_trade AS f
    LEFT JOIN mart.dim_account     AS a  ON a.account_key     = f.account_key
    LEFT JOIN mart.dim_trade_type  AS tt ON tt.trade_type_key = f.trade_type_key
    LEFT JOIN mart.dim_time_bucket AS b  ON b.time_bucket_key = f.time_bucket_key
),
s AS (   -- the same totals straight from staging
    SELECT SUM(net_pnl) FILTER (WHERE NOT is_demo)              AS live_net,
           SUM(net_pnl) FILTER (WHERE NOT is_demo AND is_valid) AS live_validated
    FROM staging.trades_clean
    WHERE NOT is_zero_exit
)
SELECT
    COUNT(*)                                                       AS fact_rows,
    COUNT(*) FILTER (WHERE NOT f.is_demo)                          AS live_rows,
    COUNT(*) FILTER (WHERE f.is_demo IS NULL)                      AS missing_account,
    COUNT(*) FILTER (WHERE f.trade_type_key IS NULL)               AS missing_trade_type,
    COUNT(*) FILTER (WHERE f.symbol_key IS NULL)                   AS missing_symbol,
    COUNT(*) FILTER (WHERE f.entry_date NOT IN (SELECT calendar_date FROM mart.dim_date)) AS missing_date,
    COUNT(*) FILTER (WHERE f.time_bucket_key = 99)                 AS outside_hours,
    COUNT(*) FILTER (WHERE f.type_session <> f.bucket_session)     AS session_mismatch,
    SUM(f.net_pnl) FILTER (WHERE NOT f.is_demo) = MAX(s.live_net)  AS live_net_matches,
    SUM(f.net_pnl) FILTER (WHERE NOT f.is_demo AND f.is_valid) = MAX(s.live_validated) AS validated_matches
FROM f CROSS JOIN s;

-- Check M3 (fact_daily): daily rows add back to fact_trade, and each account's last cumulative value = its total
-- Expect: trades_match, net_match, r_match = true; accounts_final_mismatch = 0; max_drawdown_positive = 0
-- Result 2026-12-19: pass. 662 daily rows (live and demo); all three totals match; 0 final mismatches; 0 positive drawdowns
WITH last_day AS (
    SELECT DISTINCT ON (account_key) account_key, cumulative_net_pnl
    FROM mart.fact_daily
    ORDER BY account_key, trade_date DESC
),
acct AS (
    SELECT account_key, SUM(net_pnl) AS total FROM mart.fact_trade GROUP BY account_key
)
SELECT
    (SELECT COUNT(*) FROM mart.fact_daily)                                                AS daily_rows,
    (SELECT SUM(trades) FROM mart.fact_daily) = (SELECT COUNT(*) FROM mart.fact_trade)    AS trades_match,
    (SELECT SUM(net_pnl) FROM mart.fact_daily) = (SELECT SUM(net_pnl) FROM mart.fact_trade) AS net_match,
    (SELECT SUM(net_r) FROM mart.fact_daily) = (SELECT SUM(r_proxy) FROM mart.fact_trade)   AS r_match,
    (SELECT COUNT(*) FROM last_day l JOIN acct a USING (account_key)
      WHERE l.cumulative_net_pnl <> a.total)                                               AS accounts_final_mismatch,
    (SELECT COUNT(*) FROM mart.fact_daily WHERE drawdown > 0)                              AS max_drawdown_positive;
