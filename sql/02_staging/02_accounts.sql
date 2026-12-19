-- sql/02_staging/02_accounts.sql
-- Staging step 2: one row per account, with a public alias and the live/demo flag.
-- The real account ID stays in the local database only; marts and Power BI use the alias.

DROP VIEW IF EXISTS staging.account_map CASCADE;
CREATE VIEW staging.account_map AS
WITH accounts AS (                                   -- collapse 2,564 trades to one row per account
    SELECT
        source_account_id,
        MIN(program)             AS program,         -- an account has one program name; MIN just picks it
        COUNT(DISTINCT program)  AS program_names,   -- check: must be 1 for every account
        MIN(account_type)        AS account_type,    -- day or swing
        MIN(entry_ts_et)         AS first_entry_et,
        MAX(entry_ts_et)         AS last_entry_et,
        COUNT(*)                 AS hub_rows
    FROM staging.trades_typed
    GROUP BY source_account_id
)
SELECT
    -- Number accounts 1 to 25 in order of their first trade (account ID breaks any tie)
    ROW_NUMBER() OVER (ORDER BY first_entry_et, source_account_id)::int        AS account_key,
    -- 1 becomes "Account A", 2 becomes "Account B" ... (CHR(65) is the letter A)
    'Account ' || CHR(64 + (ROW_NUMBER() OVER (ORDER BY first_entry_et, source_account_id))::int)
                                                                                AS account_alias,
    source_account_id,                               -- private; never selected into marts
    program,
    program_names,
    account_type,
    -- Rule 8: demo if the program name has one of these as a whole word (\m and \M are word edges)
    program ~* '\m(demo|free trial|practice|paper|sim)\M'                       AS is_demo,
    first_entry_et,
    last_entry_et,
    hub_rows
FROM accounts;
