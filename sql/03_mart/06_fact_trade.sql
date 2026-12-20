-- sql/03_mart/06_fact_trade.sql
-- Mart: FactTrade. One row per closed trade (2,558: 2,416 live + 142 demo; the 6 zero-exit records are left out,
-- Decision 8). Holds keys to every dimension plus the numbers. No real account or trade IDs.
-- Every join is a LEFT JOIN so no trade can drop out; the check file confirms no key is blank.
-- CREATE OR REPLACE keeps mart.fact_daily (built on this view) in place. If a column is ever renamed or
-- retyped, use DROP VIEW mart.fact_trade CASCADE instead and re-run 07_fact_daily.sql afterwards.

CREATE OR REPLACE VIEW mart.fact_trade AS
SELECT
    ROW_NUMBER() OVER (ORDER BY t.entry_ts_utc, t.source_trade_id)::int  AS trade_key,  -- public surrogate key

    -- Keys to the dimensions
    t.account_key,                                          -- to dim_account
    tt.trade_type_key,                                      -- to dim_trade_type
    s.symbol_key,                                           -- to dim_symbol
    t.entry_ts_et::date                    AS entry_date,   -- to dim_date (Decision 13: entry date everywhere)
    COALESCE(b.time_bucket_key, 99)        AS time_bucket_key,  -- to dim_time_bucket; 99 = Outside hours

    -- When
    t.entry_ts_et::time                    AS entry_time_et,
    t.exit_ts_et::date                     AS exit_date,
    t.exit_ts_et::time                     AS exit_time_et,
    t.hold_minutes,                                         -- blank for broken-time trades
    t.time_ok,

    -- Size and price
    t.shares,
    t.avg_entry_price,
    t.avg_exit_price,
    CASE                                                    -- by this trade's entry price
        WHEN t.avg_entry_price < 5  THEN 'Under $5'
        WHEN t.avg_entry_price < 20 THEN '$5 to $20'
        ELSE '$20 and over'
    END                                    AS price_bucket,

    -- Results (full precision; round only for display)
    t.gross_pnl,
    t.fees,
    t.net_pnl,
    t.r_proxy,
    t.outcome,
    t.is_valid,
    t.invalid_reason,

    -- Hold-time bucket (same definitions as sql/04_analysis/07_holding.sql); appended last so
    -- CREATE OR REPLACE VIEW can add them without dropping fact_daily
    CASE
        WHEN t.hold_minutes IS NULL  THEN 'Unknown (broken time)'
        WHEN t.hold_minutes < 1      THEN 'Under 1 min'
        WHEN t.hold_minutes < 5      THEN '1 to 5 min'
        WHEN t.hold_minutes < 30     THEN '5 to 30 min'
        WHEN t.hold_minutes < 120    THEN '30 min to 2 hours'
        WHEN t.hold_minutes < 1440   THEN '2 to 24 hours'
        WHEN t.hold_minutes < 4320   THEN '1 to 3 days'
        ELSE '3 days or more'
    END                                    AS hold_bucket,
    CASE
        WHEN t.hold_minutes IS NULL  THEN 9
        WHEN t.hold_minutes < 1      THEN 1
        WHEN t.hold_minutes < 5      THEN 2
        WHEN t.hold_minutes < 30     THEN 3
        WHEN t.hold_minutes < 120    THEN 4
        WHEN t.hold_minutes < 1440   THEN 5
        WHEN t.hold_minutes < 4320   THEN 6
        ELSE 7
    END                                    AS hold_sort              -- sort key for hold_bucket
FROM staging.trades_clean AS t
LEFT JOIN mart.dim_trade_type AS tt
       ON tt.session = t.session
      AND tt.side    = t.side
      AND tt.held_overnight IS NOT DISTINCT FROM t.held_overnight   -- treats NULL = NULL as a match
LEFT JOIN mart.dim_symbol AS s
       ON s.symbol = t.symbol
LEFT JOIN mart.dim_time_bucket AS b                                 -- range join: the bucket containing the entry time
       ON t.entry_ts_et::time >= b.start_time
      AND t.entry_ts_et::time <  b.end_time
WHERE NOT t.is_zero_exit;
