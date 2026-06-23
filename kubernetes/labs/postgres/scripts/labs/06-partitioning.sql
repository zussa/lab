-- OBJETIVO: demonstrar partition pruning e estatísticas por partição

SELECT
    child.relname                                                      AS partition,
    pg_size_pretty(pg_relation_size(child.oid))                       AS heap_size,
    pg_size_pretty(pg_total_relation_size(child.oid))                 AS total_size,
    s.n_live_tup                                                       AS live_rows
FROM pg_inherits
JOIN pg_class child ON pg_inherits.inhrelid = child.oid
JOIN pg_stat_user_tables s ON s.relname = child.relname
WHERE (SELECT relname FROM pg_class WHERE oid = pg_inherits.inhparent) = 'orders'
ORDER BY child.relname;

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*), round(avg(total), 2) AS avg_total
FROM sales.orders
WHERE created_at BETWEEN '2023-01-01' AND '2023-03-31';

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM sales.orders WHERE total > 500;

SELECT
    date_trunc('quarter', created_at)   AS quarter,
    count(*)                            AS orders,
    round(sum(total), 2)                AS revenue,
    round(avg(total), 2)                AS avg_order
FROM sales.orders
GROUP BY 1
ORDER BY 1;

SELECT
    parent.relname   AS parent_table,
    child.relname    AS partition,
    pg_get_expr(child.relpartbound, child.oid) AS bound
FROM pg_inherits
JOIN pg_class parent ON pg_inherits.inhparent = parent.oid
JOIN pg_class child  ON pg_inherits.inhrelid  = child.oid
WHERE parent.relname = 'orders'
ORDER BY child.relname;
