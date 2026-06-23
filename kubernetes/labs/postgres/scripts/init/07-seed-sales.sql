-- Task 4: Seed sales schema — 200K customers, 15M orders, 30M order_items
-- Executado contra: banco marketplace
-- Estimativa: 10-20 minutos
SET statement_timeout = 0;
SET work_mem = '256MB';
SET synchronous_commit = off;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM sales.customers LIMIT 1) THEN
    RAISE NOTICE 'sales already seeded, skipping.'; RETURN;
  END IF;
END $$;

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Lookup tables for FK resolution
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TEMP TABLE IF NOT EXISTS _sell7 AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM catalog.sellers;
CREATE INDEX IF NOT EXISTS _sell7_rn ON _sell7(rn);

CREATE TEMP TABLE IF NOT EXISTS _prod7 AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM catalog.products;
CREATE INDEX IF NOT EXISTS _prod7_rn ON _prod7(rn);

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Customers — 200K rows
-- ─────────────────────────────────────────────────────────────────────────────
INSERT INTO sales.customers (email, name, address, preferences, created_at)
SELECT
    'customer' || i || '@marketplace.lab',
    'Cliente ' || i,
    jsonb_build_object(
        'street', 'Rua das Flores, ' || (100 + i % 9900),
        'city',   (ARRAY['São Paulo','Rio de Janeiro','Belo Horizonte',
                          'Porto Alegre','Curitiba','Fortaleza','Salvador'])[1+(i%7)],
        'state',  (ARRAY['SP','RJ','MG','RS','PR','CE','BA'])[1+(i%7)],
        'zip',    lpad((10000 + i % 89999)::text, 8, '0')
    ),
    jsonb_build_object(
        'newsletter',        (i % 3 != 0),
        'preferred_payment', (ARRAY['credit_card','pix','boleto'])[1+(i%3)],
        'sms_alerts',        (i % 4 = 0)
    ),
    now() - ((i % 1095) * interval '1 day')
FROM generate_series(1, 200000) i;

DO $$ BEGIN
  RAISE NOTICE 'customers inserted: %', (SELECT count(*) FROM sales.customers);
END $$;

-- Customers lookup table (built after insert so we have the real UUIDs)
CREATE TEMP TABLE IF NOT EXISTS _cust7 AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM sales.customers;
CREATE INDEX IF NOT EXISTS _cust7_rn ON _cust7(rn);

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. Orders — 15M rows across 8 quarterly partitions
--
-- created_at formula (IDENTICAL formula must appear in order_items below):
--   timestamp '2023-01-01' + floor((i-1)::numeric / 15000000 * 730)::int * interval '1 day'
--   i=1       → 2023-01-01  (partition orders_2023_q1)
--   i=15000000 → 2023-01-01 + 729 days = 2024-12-30 (partition orders_2024_q4)
-- ─────────────────────────────────────────────────────────────────────────────
INSERT INTO sales.orders (id, customer_id, seller_id, status, total, metadata, created_at)
SELECT
    public.seed_uuid(i),
    c.id,
    s.id,
    (ARRAY['pending','confirmed','shipped','delivered','cancelled'])[
        CASE
            WHEN i % 20 IN (0,1)                  THEN 1
            WHEN i % 20 IN (2,3,4,5)              THEN 2
            WHEN i % 20 IN (6,7,8,9,10,11)        THEN 3
            WHEN i % 20 IN (12,13,14,15,16,17,18) THEN 4
            ELSE                                        5
        END
    ],
    round((9.90 + (i % 99010) * 0.01)::numeric, 2),
    jsonb_build_object(
        'payment_method', (ARRAY['credit_card','pix','boleto'])[1+(i%3)],
        'installments',   (i % 12) + 1,
        'coupon',         CASE WHEN i % 25 = 0 THEN 'PROMO10' ELSE NULL END
    ),
    timestamp '2023-01-01'
        + floor((i - 1)::numeric / 15000000 * 730)::int * interval '1 day'
FROM generate_series(1, 15000000) i
JOIN _cust7 c ON c.rn = 1 + (i % 200000)
JOIN _sell7 s ON s.rn = 1 + (i % 5000);

DO $$ BEGIN
  RAISE NOTICE 'orders inserted: %', (SELECT count(*) FROM sales.orders);
END $$;

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. Order items — 30M rows (2 per order)
--
-- order_id reconstructed via public.seed_uuid(order_i) — same as orders.id
-- order_created_at reconstructed with IDENTICAL formula — this IS the FK bridge
-- ─────────────────────────────────────────────────────────────────────────────
INSERT INTO sales.order_items
    (order_id, order_created_at, product_id, qty, unit_price, discount)
SELECT
    public.seed_uuid(order_i),
    timestamp '2023-01-01'
        + floor((order_i - 1)::numeric / 15000000 * 730)::int * interval '1 day',
    p.id,
    (1 + (order_i % 5))::smallint,
    round((4.90 + ((order_i * item_n) % 49505) * 0.01)::numeric, 2),
    round(((order_i % 31) / 100.0)::numeric, 4)
FROM (
    SELECT i AS order_i, n AS item_n
    FROM generate_series(1, 15000000) i
    CROSS JOIN generate_series(1, 2) n
) sub
JOIN _prod7 p ON p.rn = 1 + ((sub.order_i * sub.item_n) % 500000);

DO $$ BEGIN
  RAISE NOTICE 'order_items inserted: %', (SELECT count(*) FROM sales.order_items);
END $$;
