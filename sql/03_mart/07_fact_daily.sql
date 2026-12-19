-- sql/03_mart/07_fact_daily.sql
-- Mart: FactDaily. One row per account per trading day (days with at least one trade), dated by entry
-- date (Decision 13). Powers drawdown, green-day % and best/worst day.
-- Running totals use window functions: SUM() OVER (... ORDER BY date) adds up every day so far.

DROP VIEW IF EXISTS mart.fact_daily CASCADE;
CREATE VIEW mart.fact_daily AS
WITH daily AS (                                      -- step 1: collapse trades to one row per account per day
    SELECT
        account_key,
        entry_date                                   AS trade_date,
        COUNT(*)                                     AS trades,
        COUNT(*) FILTER (WHERE outcome = 'Win')      AS wins,
        COUNT(*) FILTER (WHERE outcome = 'Loss')     AS losses,
        COUNT(*) FILTER (WHERE outcome = 'Scratch')  AS scratches,
        SUM(gross_pnl)                               AS gross_pnl,
        SUM(fees)                                    AS fees,
        SUM(net_pnl)                                 AS net_pnl,
        SUM(r_proxy)                                 AS net_r      -- public unit (Decision 2)
    FROM mart.fact_trade
    GROUP BY account_key, entry_date
),
running AS (                                         -- step 2: running totals per account, in date order
    SELECT
        d.*,
        SUM(net_pnl) OVER w                          AS cumulative_net_pnl,
        SUM(net_r)   OVER w                          AS cumulative_r
    FROM daily AS d
    WINDOW w AS (PARTITION BY account_key ORDER BY trade_date
                 ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
)
SELECT                                               -- step 3: running peak and drawdown from that peak
    r.*,
    -- The peak starts at 0 (the account's starting point), so early losses count as drawdown too
    GREATEST(MAX(cumulative_net_pnl) OVER w, 0)                        AS running_peak,
    cumulative_net_pnl - GREATEST(MAX(cumulative_net_pnl) OVER w, 0)   AS drawdown,      -- 0 or negative
    GREATEST(MAX(cumulative_r) OVER w, 0)                              AS running_peak_r,
    cumulative_r - GREATEST(MAX(cumulative_r) OVER w, 0)               AS drawdown_r,
    net_pnl > 0                                                        AS is_green_day
FROM running AS r
WINDOW w AS (PARTITION BY account_key ORDER BY trade_date
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW);
