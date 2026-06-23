-- 05-seed-reference.sql
-- Executado contra: banco marketplace
-- Idempotente: só insere se tabelas estiverem vazias

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM catalog.sellers LIMIT 1) THEN
    RAISE NOTICE 'sellers already seeded, skipping.';
    RETURN;
  END IF;

  -- 5.000 sellers
  INSERT INTO catalog.sellers (name, metadata, regions, created_at)
  SELECT
      'Seller ' || i,
      jsonb_build_object(
          'rating',     round((3.0 + random() * 2.0)::numeric, 1),
          'plan',       (ARRAY['basic','pro','enterprise'])[1 + (i % 3)],
          'since_year', 2018 + (i % 7),
          'verified',   (i % 4 != 0)
      ),
      ARRAY[
          (ARRAY['SP','RJ','MG','RS','PR','BA','SC','GO','PE','CE'])[1 + (i % 10)],
          (ARRAY['SP','RJ','MG','RS','PR','BA','SC','GO','PE','CE'])[1 + ((i+3) % 10)]
      ],
      now() - ((i % 730) * interval '1 day')
  FROM generate_series(1, 5000) i;

  RAISE NOTICE 'Inserted % sellers', (SELECT count(*) FROM catalog.sellers);
END $$;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM catalog.categories LIMIT 1) THEN
    RAISE NOTICE 'categories already seeded, skipping.';
    RETURN;
  END IF;

  -- 10 categorias raiz (L1)
  INSERT INTO catalog.categories (name, parent_id)
  SELECT
      (ARRAY['Eletrônicos','Moda','Casa','Esportes','Livros',
             'Beleza','Alimentos','Brinquedos','Ferramentas','Automotivo'])[i],
      NULL
  FROM generate_series(1, 10) i;

  -- 490 subcategorias distribuídas entre os 10 roots (IDs 1-10)
  INSERT INTO catalog.categories (name, parent_id)
  SELECT
      'Categoria-' || (10 + i),
      1 + ((i - 1) % 10)
  FROM generate_series(1, 490) i;

  RAISE NOTICE 'Inserted % categories', (SELECT count(*) FROM catalog.categories);
END $$;
