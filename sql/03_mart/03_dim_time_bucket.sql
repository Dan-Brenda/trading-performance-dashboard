-- sql/03_mart/03_dim_time_bucket.sql
-- Mart: DimTimeBucket. 30-minute buckets for regular hours, plus Pre-market, After-hours and Outside hours.
-- A trade gets the bucket whose start <= its ET entry time < end (joined in fact_trade).

DROP VIEW IF EXISTS mart.dim_time_bucket CASCADE;
CREATE VIEW mart.dim_time_bucket AS
WITH regular AS (                         -- 13 half-hour buckets, 09:30 to 16:00
    SELECT s::time                              AS start_time,
           (s + INTERVAL '30 minutes')::time    AS end_time
    FROM generate_series('2000-01-01 09:30'::timestamp,
                         '2000-01-01 15:30'::timestamp,
                         INTERVAL '30 minutes') AS s
),
buckets AS (
    SELECT '04:00'::time AS start_time, '09:30'::time AS end_time, 'Pre-market'::text AS bucket_label, 'premarket'::text AS session
    UNION ALL
    SELECT start_time, end_time,
           TO_CHAR(start_time, 'HH24:MI') || ' to ' || TO_CHAR(end_time, 'HH24:MI'),
           CASE WHEN start_time = '09:30' THEN 'open_30m' ELSE 'regular' END
    FROM regular
    UNION ALL
    SELECT '16:00'::time, '20:00'::time, 'After-hours', 'afterhours'
)
SELECT
    ROW_NUMBER() OVER (ORDER BY start_time)::int   AS time_bucket_key,   -- also the sort order
    bucket_label, start_time, end_time, session
FROM buckets
UNION ALL
SELECT 99, 'Outside hours', NULL::time, NULL::time, 'outside hours';  -- before 04:00 or 20:00 and later
