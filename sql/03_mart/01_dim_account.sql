-- sql/03_mart/01_dim_account.sql
-- Mart: DimAccount. One row per account; the public face of the account table.
-- No real account IDs here: Power BI and screenshots only ever see the alias (privacy rules).

CREATE SCHEMA IF NOT EXISTS mart;

DROP VIEW IF EXISTS mart.dim_account CASCADE;
CREATE VIEW mart.dim_account AS
SELECT
    account_key,                                        -- 1 to 25, joins to fact tables
    account_alias,                                      -- Account A to Account Y
    'Trade The Pool'                    AS firm,
    program,                                            -- TTP program name, e.g. Mini BP
    account_type,                                       -- day or swing
    is_demo,
    CASE WHEN is_demo THEN 'Practice' ELSE 'Live' END   AS account_status,  -- friendlier slicer label
    first_entry_et::date                AS first_trade_date,
    last_entry_et::date                 AS last_trade_date
FROM staging.account_map;
