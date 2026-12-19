-- sql/02_staging/03_join_accounts.sql
-- Staging step 3: attach each trade's alias and live/demo flag from the account map.
-- LEFT JOIN keeps every trade; a trade with no matching account would show NULL alias and is_demo,
-- so it can't disappear silently (check: 2,564 rows, no NULL is_demo).

DROP VIEW IF EXISTS staging.trades_with_account CASCADE;
CREATE VIEW staging.trades_with_account AS
SELECT
    t.*,                       -- every column from the trades view
    m.account_key,             -- 1 to 25, used for joins later
    m.account_alias,           -- Account A to Y, the public name
    m.is_demo                  -- true for the 4 practice accounts
FROM staging.trades_typed AS t
LEFT JOIN staging.account_map AS m          -- keep every trade, even without a match
    ON t.source_account_id = m.source_account_id;   -- match on the real account ID
