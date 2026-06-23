-- OBJETIVO: demonstrar queries JSONB com GIN index e comparar com seq scan

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT id, name, price, attributes->>'color' AS color
FROM catalog.products
WHERE attributes @> '{"color": "preto"}';

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT count(*) FROM catalog.products
WHERE attributes ? 'voltage';

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT id, name, attributes, tags
FROM catalog.products
WHERE attributes @> '{"voltage": "110v"}'
  AND tags @> ARRAY['promoção'];

SET enable_indexscan  = off;
SET enable_bitmapscan = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM catalog.products WHERE attributes @> '{"color": "preto"}';

SET enable_indexscan  = on;
SET enable_bitmapscan = on;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM catalog.products WHERE attributes @> '{"color": "preto"}';

SELECT
    attributes->>'color'   AS color,
    count(*)               AS qty,
    round(avg(price), 2)   AS avg_price,
    round(min(price), 2)   AS min_price
FROM catalog.products
WHERE attributes ? 'color'
GROUP BY 1
ORDER BY 2 DESC;

UPDATE catalog.products
SET attributes = jsonb_set(attributes, '{promoted}', 'true')
WHERE attributes @> '{"color": "preto"}'
  AND price < 50.00
  AND NOT (attributes ? 'promoted');

SELECT count(*) FROM catalog.products WHERE attributes @> '{"promoted": true}';
