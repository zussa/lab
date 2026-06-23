-- OBJETIVO: comparar tamanho e custo de BTree vs GIN vs BRIN vs GiST

SELECT
    schemaname,
    tablename,
    indexname,
    pg_size_pretty(pg_relation_size(schemaname||'.'||indexname)) AS index_size,
    pg_size_pretty(pg_relation_size(schemaname||'.'||tablename)) AS table_size,
    round(
        100.0 * pg_relation_size(schemaname||'.'||indexname)
             / NULLIF(pg_relation_size(schemaname||'.'||tablename), 0),
    1) AS idx_to_table_pct
FROM pg_indexes
WHERE schemaname IN ('catalog','sales','social')
ORDER BY pg_relation_size(schemaname||'.'||indexname) DESC;

SELECT
    'BRIN (pages_per_range=128)' AS index_type,
    pg_size_pretty(pg_relation_size('sales.idx_order_events_brin')) AS size,
    pg_size_pretty(pg_relation_size('sales.order_events'))          AS table_size;

SET enable_indexscan  = off;
SET enable_bitmapscan = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM catalog.products WHERE tags @> ARRAY['promoção'];

SET enable_indexscan  = on;
SET enable_bitmapscan = on;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM catalog.products WHERE tags @> ARRAY['promoção'];

SELECT name, similarity(name, 'Produto 1000') AS sim
FROM catalog.products
WHERE name % 'Produto 1000'
ORDER BY sim DESC
LIMIT 10;

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM sales.orders
WHERE status IN ('pending', 'confirmed', 'shipped')
  AND customer_id = (SELECT customer_id FROM sales.orders LIMIT 1);

SELECT
    schemaname,
    relname,
    idx_scan,
    idx_tup_read,
    idx_tup_fetch,
    seq_scan,
    round(100.0 * idx_scan / NULLIF(idx_scan + seq_scan, 0), 1) AS idx_pct
FROM pg_stat_user_tables
WHERE schemaname IN ('catalog','sales','social')
ORDER BY idx_scan + seq_scan DESC;
