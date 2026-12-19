-- sql/03_mart/05_dim_symbol.sql
-- Mart: DimSymbol. One row per ticker. Price bucket lives on fact_trade (it depends on each trade's price).

DROP VIEW IF EXISTS mart.dim_symbol CASCADE;
CREATE VIEW mart.dim_symbol AS
SELECT
    ROW_NUMBER() OVER (ORDER BY symbol)::int   AS symbol_key,
    symbol
FROM (SELECT DISTINCT symbol FROM staging.trades_clean) AS s;
