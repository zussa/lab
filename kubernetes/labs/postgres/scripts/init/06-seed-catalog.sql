-- 06-seed-catalog.sql
-- Seeds 500K products into catalog.products
-- Depends on: catalog.sellers (5K rows), catalog.categories (500 rows, 490 subcategories)
-- search_vector is GENERATED STORED — not inserted explicitly

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM catalog.products LIMIT 1) THEN
    RAISE NOTICE 'products already seeded, skipping.';
    RETURN;
  END IF;
END $$;

-- Temp tables for efficient FK lookup
CREATE TEMP TABLE IF NOT EXISTS _sellers AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM catalog.sellers;
CREATE INDEX IF NOT EXISTS _sellers_rn ON _sellers(rn);

CREATE TEMP TABLE IF NOT EXISTS _cats AS
    SELECT id, (row_number() OVER (ORDER BY id)) AS rn
    FROM catalog.categories WHERE parent_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS _cats_rn ON _cats(rn);

-- 500K products with variable JSONB attributes per product type (i % 5)
INSERT INTO catalog.products
    (seller_id, category_id, name, description, attributes, tags, price, stock_qty, created_at)
SELECT
    s.id,
    c.id,
    'Produto ' || i,
    'Descrição detalhada do produto ' || i || '. Qualidade garantida pelo fabricante.',
    CASE (i % 5)
        WHEN 0 THEN jsonb_build_object(
            'color',    (ARRAY['preto','branco','azul','vermelho','verde'])[1+((i/5)%5)],
            'size',     (ARRAY['P','M','G','GG','XGG'])[1+((i/5)%5)],
            'weight_g', 100 + (i % 2000))
        WHEN 1 THEN jsonb_build_object(
            'voltage',         (ARRAY['110v','220v','bivolt'])[1+(i%3)],
            'warranty_months', 6 * (1 + (i % 4)),
            'power_w',         50 + (i % 2000))
        WHEN 2 THEN jsonb_build_object(
            'material', (ARRAY['algodão','poliéster','couro','linho','nylon'])[1+(i%5)],
            'gender',   (ARRAY['M','F','U'])[1+(i%3)],
            'washable', (i % 2 = 0))
        WHEN 3 THEN jsonb_build_object(
            'flavor',     (ARRAY['natural','morango','chocolate','baunilha','menta'])[1+(i%5)],
            'weight_kg',  round((0.2 + (i % 50) * 0.1)::numeric, 1),
            'organic',    (i % 5 = 0))
        ELSE jsonb_build_object(
            'brand',      'Marca-' || (1 + i % 100),
            'model',      'MOD-' || i,
            'compatible', ARRAY['SKU-' || (i%50), 'SKU-' || (i%30)])
    END,
    ARRAY[
        'tag-' || (i % 30),
        'linha-' || (i % 20),
        (ARRAY['promoção','novo','destaque','exclusivo','importado'])[1+(i%5)]
    ],
    round((9.90 + (i % 99000) * 0.01)::numeric, 2),
    (i % 500)::int,
    now() - ((i % 730) * interval '1 day')
FROM generate_series(1, 500000) i
JOIN _sellers s ON s.rn = 1 + (i % 5000)
JOIN _cats    c ON c.rn = 1 + (i % 490);

DO $$ BEGIN
  RAISE NOTICE 'products count: %', (SELECT count(*) FROM catalog.products);
END $$;
