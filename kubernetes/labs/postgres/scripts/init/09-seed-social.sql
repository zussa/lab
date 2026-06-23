SET work_mem = '64MB';
SET synchronous_commit = off;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM social.reviews LIMIT 1) THEN
    RAISE NOTICE 'reviews already seeded, skipping.'; RETURN;
  END IF;
END $$;

CREATE TEMP TABLE IF NOT EXISTS _prod9 AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM catalog.products;
CREATE INDEX IF NOT EXISTS _prod9_rn ON _prod9(rn);

CREATE TEMP TABLE IF NOT EXISTS _cust9 AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM sales.customers;
CREATE INDEX IF NOT EXISTS _cust9_rn ON _cust9(rn);

INSERT INTO social.reviews
    (product_id, customer_id, rating, body, helpful_votes, created_at)
SELECT
    p.id,
    c.id,
    1 + (i % 5),
    (ARRAY[
        'Produto excelente! Superou minhas expectativas em todos os aspectos.',
        'Boa qualidade e entrega rápida. Recomendo para todos!',
        'Produto ok, mas a embalagem poderia ser melhorada.',
        'Não recomendo. Veio com defeito e o suporte demorou muito.',
        'Exatamente como descrito. Muito satisfeito com a compra!'
    ])[1+(i%5)] || ' [Avaliação #' || i || ']',
    CASE
        WHEN i % 10 < 7 THEN ARRAY[]::INT[]
        ELSE ARRAY[(i % 1000)::int, ((i + 1) % 1000)::int, ((i + 2) % 1000)::int]
    END,
    now() - ((i % 730) * interval '1 day')
FROM generate_series(1, 2000000) i
JOIN _prod9 p ON p.rn = 1 + (i % 500000)
JOIN _cust9 c ON c.rn = 1 + (i % 200000);

DO $$ BEGIN
  RAISE NOTICE 'reviews: %', (SELECT count(*) FROM social.reviews);
END $$;
