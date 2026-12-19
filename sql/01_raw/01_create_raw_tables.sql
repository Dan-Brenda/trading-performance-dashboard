-- sql/01_raw/01_create_raw_tables.sql
-- Raw layer: exact copies of the CSVs, every column as text.
-- Nothing is cast or cleaned here; all cleaning happens in staging.
-- Re-running this drops the tables, so reload with the \copy lines below.

CREATE SCHEMA IF NOT EXISTS raw;

-- Hub file: main source (one closed trade per row, times in UTC)
DROP TABLE IF EXISTS raw.hub_trades;
CREATE TABLE raw.hub_trades (
    account_id      text,
    account_name    text,
    account_type    text,
    trade_id        text,
    symbol          text,
    side            text,
    open_utc        text,
    close_utc       text,
    entry           text,
    exit            text,
    qty             text,
    fee             text,
    pnl             text,
    is_valid        text,
    invalid_reasons text
);

-- Enriched file: cross-check only (Decision 9), times in ET
DROP TABLE IF EXISTS raw.enriched_trades;
CREATE TABLE raw.enriched_trades (
    account_id      text,
    account_name    text,
    account_type    text,
    account_group   text,   -- "group" in the file; renamed because GROUP is reserved
    era             text,
    trade_id        text,
    symbol          text,
    side            text,
    open_et         text,
    close_et        text,
    session         text,
    ah_short        text,
    held_overnight  text,
    hold_min        text,
    entry           text,
    exit            text,
    qty             text,
    fee             text,
    pnl             text,
    movepct         text,
    r_proxy         text,
    is_valid        text,
    invalid_reasons text
);

-- Load: run these in the PSQL Tool (not the Query Tool), one line each.
-- Replace <repo> with the full path to this repo, using forward slashes.
-- \copy raw.hub_trades      FROM '<repo>/data/raw/ttp_all_trades_raw.csv'      WITH (FORMAT csv, HEADER true)
-- \copy raw.enriched_trades FROM '<repo>/data/raw/ttp_all_trades_enriched.csv' WITH (FORMAT csv, HEADER true)

-- Check (expect 2564 rows, 25 accounts, 2564 distinct trade IDs):
-- SELECT COUNT(*), COUNT(DISTINCT account_id), COUNT(DISTINCT trade_id) FROM raw.hub_trades;
