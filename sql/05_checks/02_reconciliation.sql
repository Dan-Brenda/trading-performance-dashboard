-- sql/05_checks/02_reconciliation.sql
-- Reconciliation: staging totals vs TTP's hub dashboards (Phase 1 targets).
-- Dollar targets are kept in expected_values_private.md (not committed; Decision 2).
-- Live accounts only, zero-exit records excluded (Decision 8). Validated = is_valid true (Decision 7).

-- Check R1: validated net P&L per account vs the 21 hub dashboard figures
-- Expect: 21 rows; each validated_net, rounded to cents, equals the TTP hub dashboard figure for that
--         account (targets in expected_values_private.md)
-- Result 2026-12-19: pass, all 21 match to the cent (three end in 5 at the third decimal and round half away from zero)
SELECT
    account_alias,
    COUNT(*)                                 AS trades,
    SUM(net_pnl)                             AS net_pnl,
    SUM(net_pnl) FILTER (WHERE is_valid)     AS validated_net   -- only trades TTP counts as valid
FROM staging.trades_labeled
WHERE NOT is_demo                                               -- live accounts only
  AND NOT is_zero_exit                                          -- drop the 6 zero-exit records
GROUP BY account_alias                                          -- one row per account
ORDER BY validated_net;

-- Check R2: live totals
-- Expect: 2416 trades, 2246 validated trades, 170 flagged trades; dollar totals match expected_values_private.md
-- Result 2026-12-19: pass, all exact (fees carry float noise from the export past the cents)
SELECT
    COUNT(*)                                     AS live_trades,
    SUM(net_pnl)                                 AS live_net,
    COUNT(*) FILTER (WHERE is_valid)             AS validated_trades,
    SUM(net_pnl) FILTER (WHERE is_valid)         AS validated_net,
    COUNT(*) FILTER (WHERE NOT is_valid)         AS flagged_trades,
    SUM(net_pnl) FILTER (WHERE NOT is_valid)     AS flagged_net,
    SUM(fees)                                    AS live_fees
FROM staging.trades_labeled
WHERE NOT is_demo
  AND NOT is_zero_exit;
