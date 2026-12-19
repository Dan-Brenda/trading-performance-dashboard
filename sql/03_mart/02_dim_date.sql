-- sql/03_mart/02_dim_date.sql
-- Mart: DimDate. One row per calendar day, full years 2023 to 2026, so Power BI time functions work.
-- Every trade is dated by its ET entry date (Decision 13), so era lives here as a date attribute.

DROP VIEW IF EXISTS mart.dim_date CASCADE;
CREATE VIEW mart.dim_date AS
SELECT
    d::date                                   AS calendar_date,
    EXTRACT(YEAR FROM d)::int                 AS year,
    'Q' || EXTRACT(QUARTER FROM d)::int       AS quarter,
    EXTRACT(MONTH FROM d)::int                AS month_num,      -- sort key for month_name
    TO_CHAR(d, 'FMMonth')                     AS month_name,
    TO_CHAR(d, 'Mon')                         AS month_short,
    TO_CHAR(d, 'YYYY-MM')                     AS year_month,     -- sorts correctly as text
    EXTRACT(ISODOW FROM d)::int               AS weekday_num,    -- 1 = Monday ... 7 = Sunday; sort key
    TO_CHAR(d, 'FMDay')                       AS weekday_name,
    EXTRACT(WEEK FROM d)::int                 AS iso_week,
    EXTRACT(ISODOW FROM d) < 6                AS is_weekday,     -- market holidays are not removed
    -- Era (cutoffs from Phase 2; each sits in a gap with no trades)
    CASE
        WHEN d < '2024-02-24' THEN 1
        WHEN d < '2025-02-01' THEN 2
        WHEN d < '2025-11-19' THEN 3
        ELSE 4
    END                                       AS era,
    CASE
        WHEN d < '2024-02-24' THEN 'Jul 2023 to Feb 2024'
        WHEN d < '2025-02-01' THEN 'Feb 2024 to Jan 2025'
        WHEN d < '2025-11-19' THEN 'Feb 2025 to Nov 2025'
        ELSE 'Nov 2025 to Nov 2026'
    END                                       AS era_label
FROM generate_series('2023-01-01'::date, '2026-12-31'::date, INTERVAL '1 day') AS d;
