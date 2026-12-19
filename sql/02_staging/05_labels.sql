-- sql/02_staging/05_labels.sql
-- Staging step 5: outcome, session, held-overnight and era labels.
-- CASE checks each WHEN from top to bottom and stops at the first true one, so order matters.

DROP VIEW IF EXISTS staging.trades_labeled CASCADE;
CREATE VIEW staging.trades_labeled AS
SELECT
    t.*,

    -- Outcome (rule 4): Scratch if absolute net P&L is under $1.00, else Win or Loss
    CASE
        WHEN ABS(t.net_pnl) < 1.00 THEN 'Scratch'   -- checked first, so a +$0.50 trade is a Scratch, not a Win
        WHEN t.net_pnl > 0         THEN 'Win'       -- only reached if not a Scratch
        ELSE 'Loss'                                 -- everything left: net P&L of -$1.00 or worse
    END AS outcome,

    -- Session, from entry time in ET (start included, end not included)
    CASE
        WHEN t.entry_ts_et::time >= '04:00' AND t.entry_ts_et::time < '09:30' THEN 'premarket'
        WHEN t.entry_ts_et::time >= '09:30' AND t.entry_ts_et::time < '10:00' THEN 'open_30m'
        WHEN t.entry_ts_et::time >= '10:00' AND t.entry_ts_et::time < '16:00' THEN 'regular'
        WHEN t.entry_ts_et::time >= '16:00' AND t.entry_ts_et::time < '20:00' THEN 'afterhours'
        ELSE 'outside hours'                        -- before 4:00 or 20:00 and later
    END AS session,

    -- Held overnight: exit on a later ET calendar date than entry.
    -- Blank (NULL) for broken-time trades (rule 10): their times are wrong, so the answer is unknown.
    CASE
        WHEN t.time_ok THEN (t.exit_ts_et::date > t.entry_ts_et::date)
    END AS held_overnight,

    -- Era, from entry date in ET. Cutoffs sit in gaps with no trades (read from the enriched file).
    CASE
        WHEN t.entry_ts_et < '2024-02-24' THEN 1    -- last era 1 trade 2024-02-23
        WHEN t.entry_ts_et < '2025-02-01' THEN 2    -- era 2: 2024-02-28 to 2025-01-31
        WHEN t.entry_ts_et < '2025-11-19' THEN 3    -- era 3: 2025-02-03 to 2025-11-18
        ELSE 4                                      -- era 4: 2025-11-19 onward
    END AS era,
    CASE
        WHEN t.entry_ts_et < '2024-02-24' THEN 'Jul 2023 to Feb 2024'
        WHEN t.entry_ts_et < '2025-02-01' THEN 'Feb 2024 to Jan 2025'
        WHEN t.entry_ts_et < '2025-11-19' THEN 'Feb 2025 to Nov 2025'
        ELSE 'Nov 2025 to Nov 2026'
    END AS era_label
FROM staging.trades_flagged AS t;
