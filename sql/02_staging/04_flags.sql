-- sql/02_staging/04_flags.sql
-- Staging step 4: flag rows that need special handling.
-- No rows are removed here; later steps and checks filter on these flags, so every rule's count is visible.

DROP VIEW IF EXISTS staging.trades_flagged CASCADE;
CREATE VIEW staging.trades_flagged AS
SELECT
    t.*,

    -- Rule 6: open or incomplete trade (no close time or no exit price)
    (t.exit_ts_utc IS NULL OR t.avg_exit_price IS NULL)              AS is_open,

    -- Rule 11: zero-exit record (exit price 0, P&L 0; likely an account reset closeout)
    (t.avg_exit_price = 0)                                           AS is_zero_exit,

    -- Rule 10: broken time is a close before the open (from account resets)
    (t.exit_ts_utc >= t.entry_ts_utc)                                AS time_ok,

    -- Hold time in minutes; left blank when the times are broken
    CASE WHEN t.exit_ts_utc >= t.entry_ts_utc
         THEN EXTRACT(EPOCH FROM (t.exit_ts_utc - t.entry_ts_utc)) / 60.0
    END                                                              AS hold_minutes,

    -- Rule 5: possible duplicate = same account, symbol, times, size and P&L appearing more than once
    -- (COUNT(*) OVER (PARTITION BY ...) counts rows sharing those values without collapsing them)
    COUNT(*) OVER (PARTITION BY t.source_account_id, t.symbol, t.entry_ts_utc,
                                t.exit_ts_utc, t.shares, t.net_pnl) > 1  AS is_possible_dup,

    -- Rule 3 check: net P&L recomputed from prices. A long gains when exit > entry; a short when exit < entry.
    (CASE t.side WHEN 'Long' THEN 1 ELSE -1 END)
        * (t.avg_exit_price - t.avg_entry_price) * t.shares - t.fees  AS computed_net_pnl
FROM staging.trades_with_account AS t;
