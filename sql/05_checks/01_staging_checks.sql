-- sql/05_checks/01_staging_checks.sql
-- Quality checks on the staging views. Run one query at a time; expected results in comments.
-- Dollar expectations are kept in expected_values_private.md (not committed; Decision 2).

-- Check 1 (trades_typed): counts, side mapping, date range, flags
-- Expect: 2564 rows, 0 bad_side, first 2023-07-26, last 2026-11-20, 180 flagged
-- Result 2026-12-19: pass (net_all_rows is live and demo combined; value in expected_values_private.md)
SELECT
    COUNT(*)                                    AS row_count,
    COUNT(*) FILTER (WHERE side IS NULL)        AS bad_side,
    MIN(entry_ts_et)                            AS first_entry_et,
    MAX(entry_ts_et)                            AS last_entry_et,
    SUM(net_pnl)                                AS net_all_rows,
    COUNT(*) FILTER (WHERE is_valid = false)    AS flagged
FROM staging.trades_typed;

-- Check 2 (trades_typed): Eastern Time conversion on a known summer trade
-- Expect: AGIL entry_ts_et 2023-08-23 10:42:20.497 (UTC minus 4 in daylight time)
-- Result 2026-12-19: pass
SELECT symbol, entry_ts_utc, entry_ts_et
FROM staging.trades_typed
WHERE symbol = 'AGIL'
  AND entry_ts_utc::date = '2023-08-23';

-- Check 3 (account_map): one row per account, aliases, demo flag
-- Expect: 25 rows; program_names = 1 on every row; 4 rows with is_demo = true totaling 142 hub_rows
-- Result 2026-12-19: pass (max program_names = 1; 21 live / 2,422 rows, 4 demo / 142 rows)
-- (source_account_id is left out so this result is safe to screenshot)
SELECT account_key, account_alias, program, program_names, account_type, is_demo,
       first_entry_et::date AS first_day, last_entry_et::date AS last_day, hub_rows
FROM staging.account_map
ORDER BY account_key;

-- Check 4 (account_map vs enriched file): demo flag agrees with the enriched group column
-- Expect: demo group = 142 rows in 4 accounts; the SQL flag gives the same
-- Result 2026-12-19: pass (enriched: demo 142, live 2422)
SELECT account_group, COUNT(*) AS hub_rows, COUNT(DISTINCT account_id) AS accounts
FROM raw.enriched_trades
GROUP BY account_group;

SELECT is_demo, SUM(hub_rows) AS hub_rows, COUNT(*) AS accounts
FROM staging.account_map
GROUP BY is_demo;

-- Check 5 (trades_with_account): the join kept every trade and the live total reconciles
-- Expect: false = 2422 rows | true = 142 rows | no NULL is_demo row; net per group matches expected_values_private.md
-- Result 2026-12-19: pass, net exact to 4 decimals
SELECT is_demo, COUNT(*) AS trades, SUM(net_pnl) AS net
FROM staging.trades_with_account
GROUP BY is_demo;

-- Check 6 (trades_flagged): one count per cleaning rule, split live/demo
-- Expect (live row): 2422 hub_rows, 0 open, 6 zero_exit, 5 broken_time, 0 possible_dups,
--                    24 pnl_mismatch, 2416 trades; net matches expected_values_private.md
-- Result 2026-12-19: pass, every live count as expected. Demo: 142 rows, 0 open/zero-exit/broken/dup,
--                    8 pnl_mismatch, 142 trades
SELECT
    is_demo,
    COUNT(*)                                                     AS hub_rows,
    COUNT(*) FILTER (WHERE is_open)                              AS open_trades,
    COUNT(*) FILTER (WHERE is_zero_exit)                         AS zero_exit,
    COUNT(*) FILTER (WHERE NOT time_ok)                          AS broken_time,
    COUNT(*) FILTER (WHERE is_possible_dup)                      AS possible_dups,
    COUNT(*) FILTER (WHERE NOT is_zero_exit
                       AND ABS(computed_net_pnl - net_pnl) > 0.01) AS pnl_mismatch,
    COUNT(*) FILTER (WHERE NOT is_zero_exit AND NOT is_open)     AS trades,
    SUM(net_pnl) FILTER (WHERE NOT is_zero_exit AND NOT is_open) AS net
FROM staging.trades_flagged
GROUP BY is_demo;

-- Investigation 1 (trades_flagged): list the P&L mismatches to find the pattern (rule 3)
-- Safe to screenshot: alias only, no account or trade IDs
SELECT
    account_alias, is_demo, program, entry_ts_et::date AS entry_day, symbol, side,
    avg_entry_price, avg_exit_price, shares, fees,
    net_pnl, ROUND(computed_net_pnl, 4) AS computed_net_pnl,
    ROUND(net_pnl - computed_net_pnl, 4) AS diff,
    is_valid, time_ok
FROM staging.trades_flagged
WHERE NOT is_zero_exit
  AND ABS(computed_net_pnl - net_pnl) > 0.01
ORDER BY is_demo, ABS(net_pnl - computed_net_pnl) DESC;
-- Result 2026-12-19: 32 rows (24 live, 8 demo) in three patterns:
--   a) Price rounding: 16 live (Funded Ultimate BP and BP 2, shorts with averaged prices) and all 8 demo.
--      Every diff is under shares x 0.00001, the most that rounding two prices to 5 decimals can cause.
--      Their live diffs net to about zero.
--   b) Split pair: 2 live PEGY trades, Funded Mini BP, 2024-05-28; their diffs are equal and opposite, so they cancel.
--   c) Reset trades: 6 live Mini BP trades, 2023-11-21 and 2023-12-01, same symbols as the 6 zero-exit
--      records (CDIO, HCDI, BIOR, ALT, CMND, JFBR). See Investigation 2.

-- Investigation 2: do the 6 reset trades and the 6 zero-exit records belong together?
-- implied_shares = shares the P&L was actually earned on: gross P&L / price move per share.
-- If implied_shares + zero_exit_shares = trade_shares, the reset split one position across two records.
SELECT
    a.account_alias, a.symbol, a.entry_ts_et::date AS entry_day,
    a.shares                                                        AS trade_shares,
    ROUND(a.gross_pnl / ((CASE a.side WHEN 'Long' THEN 1 ELSE -1 END)
                         * (a.avg_exit_price - a.avg_entry_price)), 1) AS implied_shares,
    z.shares                                                        AS zero_exit_shares,
    a.entry_ts_et  AS trade_entry_et,  z.entry_ts_et  AS zero_exit_entry_et,
    a.exit_ts_et   AS trade_exit_et,   z.exit_ts_et   AS zero_exit_exit_et
FROM staging.trades_flagged AS a
JOIN staging.trades_flagged AS z            -- self-join: the view matched against itself
  ON  z.source_account_id = a.source_account_id
  AND z.symbol = a.symbol
  AND z.is_zero_exit
WHERE NOT a.is_zero_exit
  AND a.program = 'Mini BP'
  AND ABS(a.computed_net_pnl - a.net_pnl) > 0.01
ORDER BY a.entry_ts_et;
-- Result 2026-12-19: confirmed. On all 6 rows implied_shares + zero_exit_shares = trade_shares exactly.
-- Each reset trade and its zero-exit record are one position split in two; TTP's pnl is correct.
-- Five trade rows open at 2023-12-01 15:57:46 within 0.3 s (system-generated). Handling: Decision 12 (A).

-- Check 7 (trades_labeled): session labels agree with the enriched file, trade by trade
-- Expect: only matching pairs; no "outside hours"
-- Result 2026-12-19: pass. afterhours 359, open_30m 472, premarket 313, regular 1420 (total 2564), no mismatches
SELECT l.session AS sql_session, e.session AS enriched_session, COUNT(*) AS trades
FROM staging.trades_labeled AS l
JOIN raw.enriched_trades AS e
  ON e.trade_id::bigint = l.source_trade_id
GROUP BY l.session, e.session
ORDER BY l.session, e.session;

-- Check 8 (trades_labeled): held_overnight agrees with the enriched file
-- Expect: only matching pairs (enriched may store true/false as text such as True/False or 1/0)
-- Result 2026-12-19: 2,560 agree (2,207 false/False, 353 true/True); 4 trades SQL false, enriched True. See Investigation 4.
SELECT l.held_overnight AS sql_overnight, e.held_overnight AS enriched_overnight, COUNT(*) AS trades
FROM staging.trades_labeled AS l
JOIN raw.enriched_trades AS e
  ON e.trade_id::bigint = l.source_trade_id
GROUP BY l.held_overnight, e.held_overnight
ORDER BY l.held_overnight, e.held_overnight;

-- Investigation 3: era cutoffs used in the earlier analysis (first and last trade per era)
SELECT era,
       MIN(open_et::timestamp) AS first_trade_et,
       MAX(open_et::timestamp) AS last_trade_et,
       COUNT(*)                AS trades
FROM raw.enriched_trades
GROUP BY era
ORDER BY MIN(open_et::timestamp);
-- Result 2026-12-19 (enriched times are cut to the minute):
--   1_2023        2023-07-26 15:31 to 2024-02-23 10:26   522 trades
--   2_Feb24-Jan25 2024-02-28 09:30 to 2025-01-31 16:06   808
--   3_Feb25-Nov25 2025-02-03 16:20 to 2025-11-18 14:41   784
--   4_Nov25-now   2025-11-19 09:52 to 2026-11-20 09:34   450   (total 2,564)
-- No trades fall in the gaps, so cutoffs anywhere in each gap give the same split.

-- Investigation 4: the 4 trades where held_overnight disagrees with the enriched file
SELECT l.account_alias, l.program, l.symbol,
       l.entry_ts_et, l.exit_ts_et, l.time_ok,
       e.open_et, e.close_et, e.hold_min, e.held_overnight
FROM staging.trades_labeled AS l
JOIN raw.enriched_trades AS e
  ON e.trade_id::bigint = l.source_trade_id
WHERE l.held_overnight::text <> LOWER(e.held_overnight)
ORDER BY l.entry_ts_et;
-- Result 2026-12-19: all 4 are broken-time trades (time_ok false, negative hold_min): SIDU, LAES, NRBO, RVSN.
-- Fix: held_overnight is NULL when time_ok is false (rule 10), like hold_minutes.

-- Check 9 (trades_labeled, after the fix): held_overnight and era agree with the enriched file
-- Expect overnight: only matching pairs, plus 5 rows with sql_overnight NULL (the broken-time trades)
-- Result 2026-12-19: pass. false/False 2206, true/True 353, NULL 5 (enriched True 4, False 1)
SELECT l.held_overnight AS sql_overnight, e.held_overnight AS enriched_overnight, COUNT(*) AS trades
FROM staging.trades_labeled AS l
JOIN raw.enriched_trades AS e
  ON e.trade_id::bigint = l.source_trade_id
GROUP BY l.held_overnight, e.held_overnight
ORDER BY l.held_overnight, e.held_overnight;

-- Expect era: 1 = 1_2023 522 | 2 = 2_Feb24-Jan25 808 | 3 = 3_Feb25-Nov25 784 | 4 = 4_Nov25-now 450; no other pairs
-- Result 2026-12-19: pass, one-to-one
SELECT l.era, l.era_label, e.era AS enriched_era, COUNT(*) AS trades
FROM staging.trades_labeled AS l
JOIN raw.enriched_trades AS e
  ON e.trade_id::bigint = l.source_trade_id
GROUP BY l.era, l.era_label, e.era
ORDER BY l.era, e.era;

-- Investigation 5: which "average loss" reproduces the enriched file's R_proxy?
-- R = net P&L / absolute average loss of the trade's own account (Decision 2). Four candidate loss sets:
--   A: every trade with net P&L below zero
--   B: Loss outcome only (below -$1.00, so tiny scratch losses are left out)
--   C: valid trades with net P&L below zero
--   D: net P&L zero or below (zero-P&L rows count as losses)
-- The candidate whose match count equals the trade count is the definition the earlier analysis used.
WITH loss_avgs AS (
    SELECT
        source_account_id,
        AVG(net_pnl) FILTER (WHERE net_pnl < 0)               AS avg_loss_a,
        AVG(net_pnl) FILTER (WHERE outcome = 'Loss')          AS avg_loss_b,
        AVG(net_pnl) FILTER (WHERE net_pnl < 0 AND is_valid)  AS avg_loss_c,
        AVG(net_pnl) FILTER (WHERE net_pnl <= 0)              AS avg_loss_d
    FROM staging.trades_labeled
    GROUP BY source_account_id
)
SELECT
    COUNT(*)                                                                                   AS trades,
    COUNT(*) FILTER (WHERE NULLIF(e.r_proxy, '') IS NULL)                                      AS blank_r_proxy,
    COUNT(*) FILTER (WHERE ABS(l.net_pnl / ABS(a.avg_loss_a) - NULLIF(e.r_proxy, '')::numeric) < 0.01) AS match_a,
    COUNT(*) FILTER (WHERE ABS(l.net_pnl / ABS(a.avg_loss_b) - NULLIF(e.r_proxy, '')::numeric) < 0.01) AS match_b,
    COUNT(*) FILTER (WHERE ABS(l.net_pnl / ABS(a.avg_loss_c) - NULLIF(e.r_proxy, '')::numeric) < 0.01) AS match_c,
    COUNT(*) FILTER (WHERE ABS(l.net_pnl / ABS(a.avg_loss_d) - NULLIF(e.r_proxy, '')::numeric) < 0.01) AS match_d
FROM staging.trades_labeled AS l
JOIN loss_avgs AS a
  ON a.source_account_id = l.source_account_id
JOIN raw.enriched_trades AS e
  ON e.trade_id::bigint = l.source_trade_id;
-- Result 2026-12-19: trades 2564, blank 0, match_a 2564, match_b 1732, match_c 2564, match_d 1198.
-- A and C are identical because no flagged trade is a loser. Chosen: A (does not depend on TTP's flag).

-- Check 10 (trades_clean): R_proxy matches the enriched file, plus live outcome counts for the cleaning log
-- Expect: r_match = 2564; live win + loss + scratch = 2416
-- Result 2026-12-19: pass. r_match 2564; live wins 1060, losses 1293, scratches 63 (total 2416)
SELECT
    COUNT(*)                                                                         AS rows_total,
    COUNT(*) FILTER (WHERE ABS(c.r_proxy - e.r_proxy::numeric) < 0.01)               AS r_match,
    COUNT(*) FILTER (WHERE NOT c.is_demo AND NOT c.is_zero_exit AND c.outcome = 'Win')     AS live_wins,
    COUNT(*) FILTER (WHERE NOT c.is_demo AND NOT c.is_zero_exit AND c.outcome = 'Loss')    AS live_losses,
    COUNT(*) FILTER (WHERE NOT c.is_demo AND NOT c.is_zero_exit AND c.outcome = 'Scratch') AS live_scratches
FROM staging.trades_clean AS c
JOIN raw.enriched_trades AS e
  ON e.trade_id::bigint = c.source_trade_id;
