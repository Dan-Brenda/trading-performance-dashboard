-- sql/02_staging/01_typed.sql
-- Staging step 1: types, clean names, Eastern Time, Long/Short.
-- One row per hub row (2,564). No rows are removed here.

CREATE SCHEMA IF NOT EXISTS staging;

DROP VIEW IF EXISTS staging.trades_typed CASCADE;  -- CASCADE also drops later views built on this one; re-run those after
CREATE VIEW staging.trades_typed AS
SELECT
    account_id                          AS source_account_id,  -- real ID; replaced by an alias in the next step, never published
    account_name                        AS program,
    account_type,                                              -- day or swing
    trade_id::bigint                    AS source_trade_id,    -- staging only, never published
    UPPER(TRIM(symbol))                 AS symbol,             -- guard against stray spaces or lowercase

    CASE side                                                  -- opening side: Buy opens a long, Sell opens a short
        WHEN 'Buy'  THEN 'Long'
        WHEN 'Sell' THEN 'Short'
    END                                 AS side,               -- anything else becomes NULL, and the check below catches it

    open_utc::timestamptz               AS entry_ts_utc,       -- the "Z" in the text marks UTC
    close_utc::timestamptz              AS exit_ts_utc,
    open_utc::timestamptz  AT TIME ZONE 'America/New_York' AS entry_ts_et,  -- local ET clock time, daylight saving handled
    close_utc::timestamptz AT TIME ZONE 'America/New_York' AS exit_ts_et,

    entry::numeric                      AS avg_entry_price,
    exit::numeric                       AS avg_exit_price,
    qty::integer                        AS shares,             -- fails loudly if any qty has decimals
    fee::numeric                        AS fees,               -- positive number
    pnl::numeric                        AS net_pnl,            -- already net of fees; full precision, never rounded here
    pnl::numeric + fee::numeric         AS gross_pnl,          -- gross = net + fees (rule 3)

    is_valid::boolean                   AS is_valid,           -- 'true'/'false' text to boolean
    NULLIF(TRIM(invalid_reasons), '')   AS invalid_reason      -- blank text becomes NULL
FROM raw.hub_trades;