-- sql/02_staging/06_clean.sql
-- Staging step 6: add R_proxy and publish the final staging view that the marts read.
-- R_proxy = net P&L / absolute average losing trade of the same account (Decision 2).
-- "Losing trade" = net P&L below zero, over the account's full history (definition A, Investigation 5:
-- reproduces the enriched file on all 2,564 rows). Zero-P&L rows are not losses.

DROP VIEW IF EXISTS staging.trades_clean CASCADE;
CREATE VIEW staging.trades_clean AS
SELECT
    t.*,
    -- Window function: the average loss of this trade's account, repeated on every row of that account
    AVG(t.net_pnl) FILTER (WHERE t.net_pnl < 0)
        OVER (PARTITION BY t.source_account_id)                       AS account_avg_loss,
    -- R: how many "average losses" this trade made or lost (NULLIF guards an account with no losses)
    t.net_pnl / NULLIF(ABS(AVG(t.net_pnl) FILTER (WHERE t.net_pnl < 0)
                           OVER (PARTITION BY t.source_account_id)), 0) AS r_proxy
FROM staging.trades_labeled AS t;
