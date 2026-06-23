-- OBJETIVO: demonstrar tsvector, tsquery, ranking e highlight

EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, ts_rank(search_vector, q) AS rank
FROM catalog.products, to_tsquery('portuguese', 'produto') q
WHERE search_vector @@ q
ORDER BY rank DESC
LIMIT 20;

SELECT id, name, ts_rank(search_vector, q) AS rank
FROM catalog.products, to_tsquery('portuguese', 'produto & qualidade') q
WHERE search_vector @@ q
ORDER BY rank DESC
LIMIT 10;

SELECT id, name, ts_rank(search_vector, q) AS rank
FROM catalog.products,
     plainto_tsquery('portuguese', 'produto de qualidade garantida') q
WHERE search_vector @@ q
ORDER BY rank DESC
LIMIT 10;

SELECT
    name,
    ts_headline(
        'portuguese', coalesce(description, name), q,
        'MaxWords=20, MinWords=5, StartSel=>>>, StopSel=<<<'
    ) AS excerpt
FROM catalog.products,
     plainto_tsquery('portuguese', 'qualidade garantida') q
WHERE search_vector @@ q
LIMIT 5;

EXPLAIN (ANALYZE, BUFFERS)
SELECT r.id, r.rating, ts_rank(r.body_tsv, q) AS rank, r.body
FROM social.reviews r,
     plainto_tsquery('portuguese', 'excelente recomendo') q
WHERE r.body_tsv @@ q
ORDER BY rank DESC
LIMIT 10;

-- ts_stat sobre amostra (2M reviews = OOM; usa TABLESAMPLE para 1%)
SELECT word, ndoc, nentry
FROM ts_stat('SELECT body_tsv FROM social.reviews TABLESAMPLE SYSTEM (1)')
ORDER BY nentry DESC
LIMIT 20;
