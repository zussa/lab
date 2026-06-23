-- GIN
CREATE INDEX IF NOT EXISTS idx_products_attributes ON catalog.products USING gin (attributes);
CREATE INDEX IF NOT EXISTS idx_products_tags ON catalog.products USING gin (tags);
CREATE INDEX IF NOT EXISTS idx_products_fts ON catalog.products USING gin (search_vector);
CREATE INDEX IF NOT EXISTS idx_reviews_fts ON social.reviews USING gin (body_tsv);
CREATE INDEX IF NOT EXISTS idx_sellers_regions ON catalog.sellers USING gin (regions);

-- BRIN
CREATE INDEX IF NOT EXISTS idx_order_events_brin ON sales.order_events USING brin (occurred_at)
    WITH (pages_per_range = 128);

-- BTree parciais
CREATE INDEX IF NOT EXISTS idx_orders_active ON sales.orders (customer_id, created_at)
    WHERE status IN ('pending', 'confirmed', 'shipped');

CREATE INDEX IF NOT EXISTS idx_reviews_no_votes ON social.reviews (product_id)
    WHERE array_length(helpful_votes, 1) IS NULL;

-- BTree padrão
CREATE INDEX IF NOT EXISTS idx_products_seller   ON catalog.products (seller_id);
CREATE INDEX IF NOT EXISTS idx_products_category ON catalog.products (category_id);
CREATE INDEX IF NOT EXISTS idx_order_items_product ON sales.order_items (product_id);
CREATE INDEX IF NOT EXISTS idx_reviews_product   ON social.reviews (product_id);

-- GiST
CREATE INDEX IF NOT EXISTS idx_products_name_trgm ON catalog.products USING gist (name gist_trgm_ops);

DO $$ BEGIN
  RAISE NOTICE 'Indexes: %',
      (SELECT count(*) FROM pg_indexes WHERE schemaname IN ('catalog','sales','social'));
END $$;
