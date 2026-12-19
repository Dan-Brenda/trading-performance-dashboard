-- sql/03_mart/04_dim_trade_type.sql
-- Mart: DimTradeType (replaces DimSetup, Decision 9). Every combination of session, side and held overnight.
-- Built with CROSS JOIN so every possible type exists even if it has no trades (no orphans in Power BI).
-- Plain-language labels only: no entry rules or thresholds (Decision 10).

DROP VIEW IF EXISTS mart.dim_trade_type CASCADE;
CREATE VIEW mart.dim_trade_type AS
WITH sessions(session, session_label, session_sort) AS (
    VALUES ('premarket',     'Pre-market',        1),
           ('open_30m',      'First 30 minutes',  2),
           ('regular',       'Regular hours',     3),
           ('afterhours',    'After-hours',       4),
           ('outside hours', 'Outside hours',     5)
),
sides(side, side_sort) AS (
    VALUES ('Long', 1), ('Short', 2)
),
holds(held_overnight, hold_label, hold_sort) AS (
    VALUES (false,          'Same day',              1),
           (true,           'Overnight',             2),
           (NULL::boolean,  'Unknown (broken time)', 3)
)
SELECT
    ROW_NUMBER() OVER (ORDER BY s.session_sort, d.side_sort, h.hold_sort)::int   AS trade_type_key,
    s.session, s.session_label, s.session_sort,
    d.side,
    h.held_overnight, h.hold_label,
    s.session_label || ', ' || d.side || ', ' || h.hold_label                  AS trade_type_label
FROM sessions AS s
CROSS JOIN sides AS d          -- every session paired with every side...
CROSS JOIN holds AS h;         -- ...and every hold type: 5 x 2 x 3 = 30 rows
