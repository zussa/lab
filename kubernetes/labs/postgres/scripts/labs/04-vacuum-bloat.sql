-- OBJETIVO: medir dead tuples, bloat e comportamento do autovacuum

SELECT
    schemaname,
    relname,
    n_live_tup,
    n_dead_tup,
    round(100.0 * n_dead_tup / NULLIF(n_live_tup + n_dead_tup, 0), 2) AS dead_pct,
    last_vacuum,
    last_autovacuum,
    last_analyze,
    vacuum_count,
    autovacuum_count,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||relname))   AS total_size
FROM pg_stat_user_tables
WHERE schemaname IN ('catalog','sales','social')
ORDER BY n_dead_tup DESC;

UPDATE catalog.products
SET stock_qty = stock_qty + 1
WHERE ctid IN (
    SELECT ctid FROM catalog.products ORDER BY random() LIMIT 50000
);

SELECT relname, n_live_tup, n_dead_tup
FROM pg_stat_user_tables
WHERE relname = 'products';

VACUUM ANALYZE catalog.products;

SELECT relname, n_live_tup, n_dead_tup
FROM pg_stat_user_tables
WHERE relname = 'products';

SELECT
    relname,
    pg_size_pretty(pg_relation_size(c.oid))       AS heap_size,
    pg_size_pretty(
        pg_total_relation_size(c.oid)
        - pg_relation_size(c.oid))                AS index_size,
    round(pg_relation_size(c.oid)::numeric
          / NULLIF(s.n_live_tup, 0), 0)           AS bytes_per_live_row
FROM pg_class c
JOIN pg_stat_user_tables s ON s.relname = c.relname AND s.schemaname = n.nspname
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE s.schemaname IN ('catalog','sales','social')
ORDER BY pg_relation_size(c.oid) DESC;
