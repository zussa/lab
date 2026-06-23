# MarketplaceH1 — PostgreSQL Lab Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Criar o banco `marketplace` no k8s PostgreSQL (`labs-postgres`) com schema e-commerce de ~67M linhas que demonstra JSONB, arrays, particionamento RANGE, BRIN, GIN, GiST e full-text search via 8 lab scripts de diagnóstico.

**Architecture:** Scripts SQL idempotentes organizados em `lab/kubernetes/labs/postgres/scripts/init/`, executados por um k8s Job que monta os arquivos via ConfigMap. Os lab scripts de uso contínuo ficam em `scripts/labs/` para execução manual via WhoDB/psql.

**Tech Stack:** PostgreSQL 16.14 Alpine, kubectl 1.34, namespace `labs-postgres`, deployment `postgres` já rodando.

## Global Constraints

- Banco a criar: `marketplace` — não tocar em `labdb`
- Usuário: `labadmin` (secret `postgres-secret`, chave `password`)
- Host interno k8s: `postgres.labs-postgres.svc.cluster.local:5432`
- Host externo Docker: `172.18.0.1:30432`
- Todos os DDLs idempotentes (`CREATE … IF NOT EXISTS`)
- Seed usa `generate_series` + `public.seed_uuid()` — sem dependências externas
- Índices criados APÓS o seed (mais rápido)
- `activeDeadlineSeconds: 3600` no Job
- Repo: `/home/zussa/dev/lab/`

---

## File Map

```
lab/kubernetes/labs/postgres/
├── manifests/
│   ├── apply.sh                    # cria ConfigMap + aplica Job
│   └── init-job.yaml               # Job k8s
└── scripts/
    ├── init/
    │   ├── 00-create-db.sql        # cria banco marketplace (conecta em postgres)
    │   ├── 01-schema-catalog.sql   # extensões + seed_uuid() + schema catalog
    │   ├── 02-schema-sales.sql     # schema sales + 8 partições
    │   ├── 03-schema-social.sql    # schema social
    │   ├── 04-indexes.sql          # todos os índices (GIN/BRIN/BTree/GiST)
    │   ├── 05-seed-reference.sql   # sellers (5K) + categories (500)
    │   ├── 06-seed-catalog.sql     # products (500K)
    │   ├── 07-seed-sales.sql       # customers (200K) + orders (15M) + items (30M)
    │   ├── 08-seed-events.sql      # order_events (20M)
    │   ├── 09-seed-social.sql      # reviews (2M)
    │   └── run-all.sh              # orquestrador chamado pelo Job
    └── labs/
        ├── 01-pg-stat-activity.sql
        ├── 02-top-queries.sql
        ├── 03-missing-indexes.sql
        ├── 04-vacuum-bloat.sql
        ├── 05-jsonb-ops.sql
        ├── 06-partitioning.sql
        ├── 07-full-text-search.sql
        └── 08-index-types.sql
```

---

## Task 1: DDL — criar banco e schemas (catalog + sales + social)

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/init/00-create-db.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/init/01-schema-catalog.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/init/02-schema-sales.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/init/03-schema-social.sql`

**Interfaces:**
- Produces: banco `marketplace`, function `public.seed_uuid(BIGINT)`, schemas `catalog`, `sales`, `social`, todas as tabelas

- [ ] **Step 1: Criar estrutura de diretórios**

```bash
mkdir -p /home/zussa/dev/lab/kubernetes/labs/postgres/scripts/init
mkdir -p /home/zussa/dev/lab/kubernetes/labs/postgres/scripts/labs
mkdir -p /home/zussa/dev/lab/kubernetes/labs/postgres/manifests
```

- [ ] **Step 2: Escrever 00-create-db.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/00-create-db.sql`

```sql
-- Executado contra: banco postgres
-- Idempotente: não recria se já existir
SELECT 'CREATE DATABASE marketplace OWNER labadmin'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'marketplace')\gexec
```

- [ ] **Step 3: Escrever 01-schema-catalog.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/01-schema-catalog.sql`

```sql
-- Executado contra: banco marketplace

-- Extensões
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
CREATE EXTENSION IF NOT EXISTS pg_buffercache;

-- Helper: UUID determinístico a partir de inteiro (para FKs no seed)
CREATE OR REPLACE FUNCTION public.seed_uuid(seed BIGINT) RETURNS UUID AS $$
    SELECT (
        substr(md5($1::text), 1, 8) || '-' ||
        substr(md5($1::text), 9, 4) || '-4' ||
        substr(md5($1::text), 14, 3) || '-a' ||
        substr(md5($1::text), 18, 3) || '-' ||
        substr(md5($1::text), 21, 12)
    )::uuid;
$$ LANGUAGE sql IMMUTABLE;

-- Schema catalog
CREATE SCHEMA IF NOT EXISTS catalog;

CREATE TABLE IF NOT EXISTS catalog.sellers (
    id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    name       TEXT        NOT NULL,
    metadata   JSONB       NOT NULL DEFAULT '{}',
    regions    TEXT[]      NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS catalog.categories (
    id        SERIAL PRIMARY KEY,
    name      TEXT NOT NULL,
    parent_id INT  REFERENCES catalog.categories(id)
);

CREATE TABLE IF NOT EXISTS catalog.products (
    id            UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    seller_id     UUID         NOT NULL REFERENCES catalog.sellers(id),
    category_id   INT          NOT NULL REFERENCES catalog.categories(id),
    name          TEXT         NOT NULL,
    description   TEXT,
    attributes    JSONB        NOT NULL DEFAULT '{}',
    tags          TEXT[]       NOT NULL DEFAULT '{}',
    price         NUMERIC(12,2) NOT NULL CHECK (price >= 0),
    stock_qty     INT          NOT NULL DEFAULT 0,
    search_vector TSVECTOR GENERATED ALWAYS AS (
        to_tsvector('portuguese', name || ' ' || coalesce(description, ''))
    ) STORED,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
```

- [ ] **Step 4: Escrever 02-schema-sales.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/02-schema-sales.sql`

```sql
-- Executado contra: banco marketplace
CREATE SCHEMA IF NOT EXISTS sales;

CREATE TABLE IF NOT EXISTS sales.customers (
    id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    email       TEXT         NOT NULL UNIQUE,
    name        TEXT         NOT NULL,
    address     JSONB        NOT NULL DEFAULT '{}',
    preferences JSONB        NOT NULL DEFAULT '{}',
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- Tabela particionada por RANGE(created_at) — feature principal
CREATE TABLE IF NOT EXISTS sales.orders (
    id          UUID          NOT NULL DEFAULT gen_random_uuid(),
    customer_id UUID          NOT NULL REFERENCES sales.customers(id),
    seller_id   UUID          NOT NULL REFERENCES catalog.sellers(id),
    status      TEXT          NOT NULL CHECK (status IN
                    ('pending','confirmed','shipped','delivered','cancelled')),
    total       NUMERIC(12,2) NOT NULL CHECK (total >= 0),
    metadata    JSONB         NOT NULL DEFAULT '{}',
    created_at  TIMESTAMPTZ   NOT NULL,
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

-- 8 partições trimestrais: 2023-Q1 a 2024-Q4
CREATE TABLE IF NOT EXISTS sales.orders_2023_q1 PARTITION OF sales.orders
    FOR VALUES FROM ('2023-01-01') TO ('2023-04-01');
CREATE TABLE IF NOT EXISTS sales.orders_2023_q2 PARTITION OF sales.orders
    FOR VALUES FROM ('2023-04-01') TO ('2023-07-01');
CREATE TABLE IF NOT EXISTS sales.orders_2023_q3 PARTITION OF sales.orders
    FOR VALUES FROM ('2023-07-01') TO ('2023-10-01');
CREATE TABLE IF NOT EXISTS sales.orders_2023_q4 PARTITION OF sales.orders
    FOR VALUES FROM ('2023-10-01') TO ('2024-01-01');
CREATE TABLE IF NOT EXISTS sales.orders_2024_q1 PARTITION OF sales.orders
    FOR VALUES FROM ('2024-01-01') TO ('2024-04-01');
CREATE TABLE IF NOT EXISTS sales.orders_2024_q2 PARTITION OF sales.orders
    FOR VALUES FROM ('2024-04-01') TO ('2024-07-01');
CREATE TABLE IF NOT EXISTS sales.orders_2024_q3 PARTITION OF sales.orders
    FOR VALUES FROM ('2024-07-01') TO ('2024-10-01');
CREATE TABLE IF NOT EXISTS sales.orders_2024_q4 PARTITION OF sales.orders
    FOR VALUES FROM ('2024-10-01') TO ('2025-01-01');

-- FK inclui created_at (partition key obrigatório em PG 16)
CREATE TABLE IF NOT EXISTS sales.order_items (
    order_id         UUID          NOT NULL,
    order_created_at TIMESTAMPTZ   NOT NULL,
    product_id       UUID          NOT NULL REFERENCES catalog.products(id),
    qty              SMALLINT      NOT NULL DEFAULT 1 CHECK (qty > 0),
    unit_price       NUMERIC(12,2) NOT NULL CHECK (unit_price >= 0),
    discount         NUMERIC(5,4)  NOT NULL DEFAULT 0 CHECK (discount BETWEEN 0 AND 1),
    FOREIGN KEY (order_id, order_created_at) REFERENCES sales.orders(id, created_at)
);

-- Append-only event log — sem FK para máxima velocidade de insert
CREATE TABLE IF NOT EXISTS sales.order_events (
    id          BIGSERIAL    PRIMARY KEY,
    order_id    UUID         NOT NULL,
    event_type  TEXT         NOT NULL CHECK (event_type IN
                    ('created','payment_confirmed','shipped','delivered','cancelled')),
    payload     JSONB        NOT NULL DEFAULT '{}',
    occurred_at TIMESTAMPTZ  NOT NULL DEFAULT now()
);
```

- [ ] **Step 5: Escrever 03-schema-social.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/03-schema-social.sql`

```sql
-- Executado contra: banco marketplace
CREATE SCHEMA IF NOT EXISTS social;

CREATE TABLE IF NOT EXISTS social.reviews (
    id            BIGSERIAL    PRIMARY KEY,
    product_id    UUID         NOT NULL REFERENCES catalog.products(id),
    customer_id   UUID         NOT NULL REFERENCES sales.customers(id),
    rating        SMALLINT     NOT NULL CHECK (rating BETWEEN 1 AND 5),
    body          TEXT         NOT NULL,
    body_tsv      TSVECTOR GENERATED ALWAYS AS (
                      to_tsvector('portuguese', body)
                  ) STORED,
    helpful_votes INT[]        NOT NULL DEFAULT '{}',
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT now()
);
```

- [ ] **Step 6: Validar DDL aplicando manualmente**

```bash
PGPASSWORD=c91b850d966a72463ed87165e1d4bf7bb7f8eac4f8bcd36b

# Criar banco
psql -h 172.18.0.1 -p 30432 -U labadmin -d postgres \
  -f lab/kubernetes/labs/postgres/scripts/init/00-create-db.sql

# Criar schemas
for f in 01 02 03; do
  psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace \
    -f lab/kubernetes/labs/postgres/scripts/init/${f}-schema-*.sql
done
```

Verificar:
```sql
-- Conectar em marketplace
\dn
-- Esperado: catalog, public, sales, social

\dt catalog.*
-- Esperado: categories, products, sellers

\dt sales.*
-- Esperado: customers, order_events, order_items, orders, orders_2023_q1..q4, orders_2024_q1..q4

\dt social.*
-- Esperado: reviews
```

- [ ] **Step 7: Commit**

```bash
cd /home/zussa/dev/lab
git add kubernetes/labs/postgres/scripts/init/0{0,1,2,3}-*.sql
git commit -m "feat(postgres-lab): DDL schemas catalog, sales, social + seed_uuid helper"
```

---

## Task 2: Seed — reference data (sellers + categories)

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/init/05-seed-reference.sql`

**Interfaces:**
- Consumes: `catalog.sellers`, `catalog.categories` (Task 1)
- Produces: 5.000 sellers + 500 categories disponíveis para FK nos próximos seeds

- [ ] **Step 1: Escrever 05-seed-reference.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/05-seed-reference.sql`

```sql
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
```

- [ ] **Step 2: Aplicar e validar**

```bash
psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace \
  -f lab/kubernetes/labs/postgres/scripts/init/05-seed-reference.sql
```

```sql
SELECT count(*) FROM catalog.sellers;    -- 5000
SELECT count(*) FROM catalog.categories; -- 500
SELECT count(*) FROM catalog.categories WHERE parent_id IS NULL; -- 10
```

- [ ] **Step 3: Commit**

```bash
git add kubernetes/labs/postgres/scripts/init/05-seed-reference.sql
git commit -m "feat(postgres-lab): seed sellers (5K) + categories (500)"
```

---

## Task 3: Seed — catalog.products (500K)

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/init/06-seed-catalog.sql`

**Interfaces:**
- Consumes: `catalog.sellers` (5K rows, Task 2), `catalog.categories` (500 rows, Task 2)
- Produces: 500.000 produtos com `attributes JSONB`, `tags TEXT[]`, `search_vector TSVECTOR`

- [ ] **Step 1: Escrever 06-seed-catalog.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/06-seed-catalog.sql`

```sql
-- Executado contra: banco marketplace
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM catalog.products LIMIT 1) THEN
    RAISE NOTICE 'products already seeded, skipping.';
    RETURN;
  END IF;
END $$;

-- Temp tables para FK lookup eficiente
CREATE TEMP TABLE IF NOT EXISTS _sellers AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM catalog.sellers;
CREATE INDEX IF NOT EXISTS _sellers_rn ON _sellers(rn);

CREATE TEMP TABLE IF NOT EXISTS _cats AS
    SELECT id, (row_number() OVER (ORDER BY id)) AS rn
    FROM catalog.categories WHERE parent_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS _cats_rn ON _cats(rn);

-- 500K produtos com JSONB variando por categoria de produto (i % 5)
INSERT INTO catalog.products
    (seller_id, category_id, name, description, attributes, tags, price, stock_qty, created_at)
SELECT
    s.id,
    c.id,
    'Produto ' || i,
    'Descrição detalhada do produto ' || i || '. Qualidade garantida pelo fabricante.',
    CASE (i % 5)
        WHEN 0 THEN jsonb_build_object(
            'color',    (ARRAY['preto','branco','azul','vermelho','verde'])[1+(i%5)],
            'size',     (ARRAY['P','M','G','GG','XGG'])[1+(i%5)],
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
```

- [ ] **Step 2: Aplicar e validar (pode levar 2-3 min)**

```bash
psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace \
  -f lab/kubernetes/labs/postgres/scripts/init/06-seed-catalog.sql
```

```sql
SELECT count(*) FROM catalog.products;  -- 500000
SELECT attributes->>'color' AS color, count(*) 
FROM catalog.products WHERE attributes ? 'color'
GROUP BY 1 ORDER BY 2 DESC LIMIT 3;    -- 5 cores, ~50K cada
```

- [ ] **Step 3: Commit**

```bash
git add kubernetes/labs/postgres/scripts/init/06-seed-catalog.sql
git commit -m "feat(postgres-lab): seed products (500K) com JSONB variável por categoria"
```

---

## Task 4: Seed — sales (customers + orders 15M + order_items 30M)

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/init/07-seed-sales.sql`

**Interfaces:**
- Consumes: `catalog.sellers`, `catalog.products`, `public.seed_uuid()` (Task 1)
- Produces: 200K customers, 15M orders distribuídos em 8 partições, 30M order_items

**Nota:** `seed_uuid(i)` gera UUID determinístico de `i` — orders usa `seed_uuid(i)` e order_items reconstrói o mesmo UUID. Evita temp table de 15M UUIDs.

- [ ] **Step 1: Escrever 07-seed-sales.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/07-seed-sales.sql`

```sql
-- Executado contra: banco marketplace
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM sales.customers LIMIT 1) THEN
    RAISE NOTICE 'sales already seeded, skipping.'; RETURN;
  END IF;
END $$;

-- Lookup tables
CREATE TEMP TABLE IF NOT EXISTS _sell7 AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM catalog.sellers;
CREATE INDEX IF NOT EXISTS _sell7_rn ON _sell7(rn);

CREATE TEMP TABLE IF NOT EXISTS _prod7 AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM catalog.products;
CREATE INDEX IF NOT EXISTS _prod7_rn ON _prod7(rn);

-- 200K customers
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
  RAISE NOTICE 'customers: %', (SELECT count(*) FROM sales.customers);
END $$;

CREATE TEMP TABLE IF NOT EXISTS _cust7 AS
    SELECT id, (row_number() OVER (ORDER BY created_at)) AS rn FROM sales.customers;
CREATE INDEX IF NOT EXISTS _cust7_rn ON _cust7(rn);

-- Fórmula de created_at: distribuição proporcional sobre 730 dias
-- i=1 → 2023-01-01, i=15M → 2024-12-30 (monotônico para partition pruning claro)
-- Mesma fórmula usada em order_items para reconstruir o valor
--   order_created_at(i) = '2023-01-01' + floor((i-1)/15000000.0 * 730) dias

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
  RAISE NOTICE 'orders: %', (SELECT count(*) FROM sales.orders);
END $$;

-- 30M order_items (2 por pedido)
-- Reconstrói order_id e order_created_at com a mesma fórmula dos orders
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
  RAISE NOTICE 'order_items: %', (SELECT count(*) FROM sales.order_items);
END $$;
```

- [ ] **Step 2: Aplicar (estimativa: 10-15 min)**

```bash
psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace \
  -f lab/kubernetes/labs/postgres/scripts/init/07-seed-sales.sql
```

- [ ] **Step 3: Validar**

```sql
SELECT count(*) FROM sales.customers;    -- 200000
SELECT count(*) FROM sales.orders;       -- 15000000
SELECT count(*) FROM sales.order_items;  -- 30000000

-- Confirmar distribuição por partição
SELECT tableoid::regclass AS partition, count(*)
FROM sales.orders GROUP BY 1 ORDER BY 1;
-- Esperado: ~1.875M por partição (8 partições)

-- Confirmar que seed_uuid é FK válido
SELECT count(*) FROM sales.order_items oi
JOIN sales.orders o ON o.id = oi.order_id AND o.created_at = oi.order_created_at
LIMIT 1;  -- deve retornar 1 sem erro
```

- [ ] **Step 4: Commit**

```bash
git add kubernetes/labs/postgres/scripts/init/07-seed-sales.sql
git commit -m "feat(postgres-lab): seed customers (200K) + orders (15M) + order_items (30M)"
```

---

## Task 5: Seed — order_events (20M) + reviews (2M)

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/init/08-seed-events.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/init/09-seed-social.sql`

**Interfaces:**
- Consumes: `public.seed_uuid()`, `catalog.products`, `sales.customers`
- Produces: 20M events com `occurred_at` monotônico (ideal para BRIN), 2M reviews com `body_tsv`

- [ ] **Step 1: Escrever 08-seed-events.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/08-seed-events.sql`

```sql
-- occurred_at é estritamente crescente com i → correlação física = 100%
-- Isso é o que torna BRIN eficiente nesta tabela
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM sales.order_events LIMIT 1) THEN
    RAISE NOTICE 'order_events already seeded, skipping.'; RETURN;
  END IF;
END $$;

INSERT INTO sales.order_events (order_id, event_type, payload, occurred_at)
SELECT
    public.seed_uuid(1 + (i % 15000000)),
    (ARRAY['created','payment_confirmed','shipped','delivered','cancelled'])[1+(i%5)],
    jsonb_build_object(
        'source',      (ARRAY['api','webhook','manual','system'])[1+(i%4)],
        'duration_ms', 10 + (i % 990),
        'attempt',     (i % 3) + 1
    ),
    -- Distribuição monotonicamente crescente: 20M eventos em 730 dias
    timestamp '2023-01-01'
        + floor((i - 1)::numeric / 20000000 * 730)::int * interval '1 day'
        + (i % 86400) * interval '1 second'
FROM generate_series(1, 20000000) i;

DO $$ BEGIN
  RAISE NOTICE 'order_events: %', (SELECT count(*) FROM sales.order_events);
END $$;
```

- [ ] **Step 2: Escrever 09-seed-social.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/09-seed-social.sql`

```sql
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
```

- [ ] **Step 3: Aplicar e validar**

```bash
psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace \
  -f lab/kubernetes/labs/postgres/scripts/init/08-seed-events.sql

psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace \
  -f lab/kubernetes/labs/postgres/scripts/init/09-seed-social.sql
```

```sql
SELECT count(*) FROM sales.order_events;  -- 20000000
SELECT count(*) FROM social.reviews;      -- 2000000

-- Verificar que occurred_at é monotônico (BRIN precisa disso)
SELECT min(occurred_at), max(occurred_at) FROM sales.order_events;
-- Esperado: 2023-01-01 → ~2024-12-30

-- Verificar body_tsv gerado
SELECT id, body_tsv IS NOT NULL AS has_tsv FROM social.reviews LIMIT 3;
-- Esperado: true para todos
```

- [ ] **Step 4: Commit**

```bash
git add kubernetes/labs/postgres/scripts/init/08-seed-events.sql \
        kubernetes/labs/postgres/scripts/init/09-seed-social.sql
git commit -m "feat(postgres-lab): seed order_events (20M) + reviews (2M)"
```

---

## Task 6: Indexes

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/init/04-indexes.sql`

**Interfaces:**
- Consumes: todas as tabelas com dados (Tasks 2–5)
- Produces: GIN (5), BRIN (1), BTree parciais (2), BTree padrão (4), GiST (1)

- [ ] **Step 1: Escrever 04-indexes.sql**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/04-indexes.sql`

```sql
-- Executado contra: banco marketplace, APÓS seed completo

-- GIN: estruturas não-escalares (JSONB, arrays, tsvector)
CREATE INDEX IF NOT EXISTS idx_products_attributes
    ON catalog.products USING gin (attributes);

CREATE INDEX IF NOT EXISTS idx_products_tags
    ON catalog.products USING gin (tags);

CREATE INDEX IF NOT EXISTS idx_products_fts
    ON catalog.products USING gin (search_vector);

CREATE INDEX IF NOT EXISTS idx_reviews_fts
    ON social.reviews USING gin (body_tsv);

CREATE INDEX IF NOT EXISTS idx_sellers_regions
    ON catalog.sellers USING gin (regions);

-- BRIN: coluna monotonicamente crescente (append-only → correlação física alta)
CREATE INDEX IF NOT EXISTS idx_order_events_brin
    ON sales.order_events USING brin (occurred_at)
    WITH (pages_per_range = 128);

-- BTree parciais: filtros seletivos frequentes
CREATE INDEX IF NOT EXISTS idx_orders_active
    ON sales.orders (customer_id, created_at)
    WHERE status IN ('pending', 'confirmed', 'shipped');

CREATE INDEX IF NOT EXISTS idx_reviews_no_votes
    ON social.reviews (product_id)
    WHERE array_length(helpful_votes, 1) IS NULL;

-- BTree padrão: FKs e lookups comuns
CREATE INDEX IF NOT EXISTS idx_products_seller   ON catalog.products (seller_id);
CREATE INDEX IF NOT EXISTS idx_products_category ON catalog.products (category_id);
CREATE INDEX IF NOT EXISTS idx_order_items_product ON sales.order_items (product_id);
CREATE INDEX IF NOT EXISTS idx_reviews_product   ON social.reviews (product_id);

-- GiST: trigram similarity search em nome de produto
CREATE INDEX IF NOT EXISTS idx_products_name_trgm
    ON catalog.products USING gist (name gist_trgm_ops);

DO $$ BEGIN
  RAISE NOTICE 'Indexes criados: %',
      (SELECT count(*) FROM pg_indexes WHERE schemaname IN ('catalog','sales','social'));
END $$;
```

- [ ] **Step 2: Aplicar (estimativa: 5-10 min para GIN em 500K rows)**

```bash
psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace \
  -f lab/kubernetes/labs/postgres/scripts/init/04-indexes.sql
```

- [ ] **Step 3: Validar**

```sql
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname IN ('catalog','sales','social')
ORDER BY schemaname, tablename, indexname;
-- Esperado: ~14 índices

-- Verificar tamanho BRIN vs tabela
SELECT
    pg_size_pretty(pg_relation_size('sales.order_events')) AS table_size,
    pg_size_pretty(pg_relation_size('sales.idx_order_events_brin')) AS brin_size;
-- Esperado: BRIN < 1% do tamanho da tabela
```

- [ ] **Step 4: Commit**

```bash
git add kubernetes/labs/postgres/scripts/init/04-indexes.sql
git commit -m "feat(postgres-lab): indexes GIN/BRIN/BTree/GiST pós-seed"
```

---

## Task 7: run-all.sh + k8s manifests

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/init/run-all.sh`
- Create: `lab/kubernetes/labs/postgres/manifests/init-job.yaml`
- Create: `lab/kubernetes/labs/postgres/manifests/apply.sh`

**Interfaces:**
- Consumes: todos os scripts de init (Tasks 1–6)
- Produces: Job k8s que executa seed completo em `labs-postgres`

- [ ] **Step 1: Escrever run-all.sh**

Arquivo: `lab/kubernetes/labs/postgres/scripts/init/run-all.sh`

```bash
#!/bin/sh
set -eu

PSQL="psql -h ${PGHOST} -p ${PGPORT:-5432} -U ${PGUSER} -v ON_ERROR_STOP=1"
DIR=/scripts

log() { echo "[$(date '+%H:%M:%S')] $*"; }

log "=== 00 create-db (contra postgres) ==="
$PSQL -d postgres -f "$DIR/00-create-db.sql"

log "=== 01 schema-catalog ==="
$PSQL -d marketplace -f "$DIR/01-schema-catalog.sql"

log "=== 02 schema-sales ==="
$PSQL -d marketplace -f "$DIR/02-schema-sales.sql"

log "=== 03 schema-social ==="
$PSQL -d marketplace -f "$DIR/03-schema-social.sql"

log "=== 05 seed-reference ==="
$PSQL -d marketplace -f "$DIR/05-seed-reference.sql"

log "=== 06 seed-catalog (500K produtos) ==="
$PSQL -d marketplace -f "$DIR/06-seed-catalog.sql"

log "=== 07 seed-sales (200K customers + 15M orders + 30M items) ==="
$PSQL -d marketplace -f "$DIR/07-seed-sales.sql"

log "=== 08 seed-events (20M events) ==="
$PSQL -d marketplace -f "$DIR/08-seed-events.sql"

log "=== 09 seed-social (2M reviews) ==="
$PSQL -d marketplace -f "$DIR/09-seed-social.sql"

log "=== 04 indexes (GIN/BRIN/BTree/GiST) ==="
$PSQL -d marketplace -f "$DIR/04-indexes.sql"

log "=== CONCLUÍDO ==="
$PSQL -d marketplace -c "
SELECT schemaname, relname, n_live_tup AS rows
FROM pg_stat_user_tables
WHERE schemaname IN ('catalog','sales','social')
ORDER BY n_live_tup DESC;"
```

- [ ] **Step 2: Escrever init-job.yaml**

Arquivo: `lab/kubernetes/labs/postgres/manifests/init-job.yaml`

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: marketplace-init
  namespace: labs-postgres
  labels:
    app: marketplace-init
spec:
  activeDeadlineSeconds: 3600
  backoffLimit: 0
  template:
    metadata:
      labels:
        app: marketplace-init
    spec:
      restartPolicy: Never
      containers:
        - name: psql-runner
          image: postgres:16-alpine
          command: ["/bin/sh", "/scripts/run-all.sh"]
          env:
            - name: PGHOST
              value: postgres.labs-postgres.svc.cluster.local
            - name: PGPORT
              value: "5432"
            - name: PGUSER
              value: labadmin
            - name: PGPASSWORD
              valueFrom:
                secretKeyRef:
                  name: postgres-secret
                  key: password
          volumeMounts:
            - name: init-scripts
              mountPath: /scripts
      volumes:
        - name: init-scripts
          configMap:
            name: marketplace-init-scripts
            defaultMode: 0755
```

- [ ] **Step 3: Escrever apply.sh**

Arquivo: `lab/kubernetes/labs/postgres/manifests/apply.sh`

```bash
#!/bin/sh
set -eu

NAMESPACE=labs-postgres
SCRIPTS="$(dirname "$0")/../scripts/init"

echo "=== Criando ConfigMap com scripts de init ==="
kubectl create configmap marketplace-init-scripts \
  -n "$NAMESPACE" \
  --from-file="$SCRIPTS" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "=== Aplicando Job ==="
kubectl delete job marketplace-init -n "$NAMESPACE" --ignore-not-found
kubectl apply -f "$(dirname "$0")/init-job.yaml"

echo "=== Aguardando início do pod ==="
kubectl wait --for=condition=Ready pod \
  -l app=marketplace-init \
  -n "$NAMESPACE" \
  --timeout=60s 2>/dev/null || true

echo "=== Logs (Ctrl+C para sair, job continua rodando) ==="
kubectl logs -f -l app=marketplace-init -n "$NAMESPACE"
```

- [ ] **Step 4: Tornar scripts executáveis e aplicar**

```bash
chmod +x lab/kubernetes/labs/postgres/scripts/init/run-all.sh
chmod +x lab/kubernetes/labs/postgres/manifests/apply.sh

cd lab/kubernetes/labs/postgres/manifests
./apply.sh
```

- [ ] **Step 5: Verificar Job**

```bash
# Acompanhar progresso
kubectl logs -f job/marketplace-init -n labs-postgres

# Verificar status final
kubectl get job marketplace-init -n labs-postgres
# Esperado: COMPLETIONS: 1/1

# Validar contagens finais
kubectl exec -n labs-postgres deployment/postgres -- \
  psql -U labadmin -d marketplace -c "
  SELECT schemaname, relname, n_live_tup AS rows
  FROM pg_stat_user_tables
  WHERE schemaname IN ('catalog','sales','social')
  ORDER BY n_live_tup DESC;"
```

Saída esperada:
```
 schemaname |   relname    |   rows
------------+--------------+----------
 sales      | order_items  | 30000000
 sales      | orders       | 15000000
 sales      | order_events | 20000000
 social     | reviews      |  2000000
 catalog    | products     |   500000
 sales      | customers    |   200000
 catalog    | sellers      |     5000
 catalog    | categories   |      500
```

- [ ] **Step 6: Commit**

```bash
cd /home/zussa/dev/lab
git add kubernetes/labs/postgres/
git commit -m "feat(postgres-lab): run-all.sh + k8s Job manifests para seed marketplace"
```

---

## Task 8: Lab scripts de diagnóstico (01–04)

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/labs/01-pg-stat-activity.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/labs/02-top-queries.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/labs/03-missing-indexes.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/labs/04-vacuum-bloat.sql`

**Interfaces:**
- Consumes: banco `marketplace` seedado
- Produces: queries prontas para diagnóstico DBA executadas via WhoDB/psql

- [ ] **Step 1: Escrever 01-pg-stat-activity.sql**

```sql
-- OBJETIVO: diagnosticar sessões ativas, locks e wait events
-- PRÉ-REQUISITO: banco marketplace seedado
-- COMO USAR: psql -d marketplace -f 01-pg-stat-activity.sql

-- 1. Sessões ativas com wait events e duração
SELECT
    pid,
    usename,
    application_name,
    state,
    wait_event_type,
    wait_event,
    now() - query_start     AS duration,
    left(query, 100)        AS query_snippet
FROM pg_stat_activity
WHERE state != 'idle'
  AND pid != pg_backend_pid()
ORDER BY duration DESC NULLS LAST;

-- 2. Locks bloqueados (waiting = true)
SELECT
    blocked.pid                         AS blocked_pid,
    blocked_activity.query              AS blocked_query,
    blocker.pid                         AS blocker_pid,
    blocker_activity.query              AS blocker_query,
    blocked.locktype,
    blocked.relation::regclass          AS locked_table
FROM pg_locks blocked
JOIN pg_stat_activity blocked_activity  ON blocked_activity.pid = blocked.pid
JOIN pg_locks blocker                   ON blocker.granted
                                       AND blocker.locktype = blocked.locktype
                                       AND blocker.relation = blocked.relation
JOIN pg_stat_activity blocker_activity  ON blocker_activity.pid = blocker.pid
WHERE NOT blocked.granted;

-- 3. Conexões por estado
SELECT state, count(*) AS connections
FROM pg_stat_activity
GROUP BY state
ORDER BY connections DESC;

-- 4. Como simular lock: abrir sessão paralela com:
--    BEGIN;
--    UPDATE catalog.products SET stock_qty = 0 WHERE id = (SELECT id FROM catalog.products LIMIT 1);
--    (manter aberto — não commitar)
-- Então rodar UPDATE na mesma linha aqui e observar pg_locks acima
```

- [ ] **Step 2: Escrever 02-top-queries.sql**

```sql
-- OBJETIVO: identificar top queries por CPU, I/O e calls (pg_stat_statements)
-- PRÉ-REQUISITO: CREATE EXTENSION pg_stat_statements (feito em 01-schema-catalog.sql)
-- DICA: gerar carga com lab scripts 05-08 antes de consultar

-- Resetar estatísticas (opcional, para baseline limpo)
-- SELECT pg_stat_statements_reset();

-- 1. Top 10 por tempo total de execução
SELECT
    calls,
    round(total_exec_time::numeric, 0)  AS total_ms,
    round(mean_exec_time::numeric, 2)   AS avg_ms,
    round(stddev_exec_time::numeric, 2) AS stddev_ms,
    rows,
    shared_blks_hit                     AS cache_hits,
    shared_blks_read                    AS disk_reads,
    left(query, 120)                    AS query_snippet
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = 'marketplace')
ORDER BY total_exec_time DESC
LIMIT 10;

-- 2. Top 10 por disk reads por call (candidatas a índice)
SELECT
    calls,
    round(mean_exec_time::numeric, 2)                                         AS avg_ms,
    round(shared_blks_read::numeric / NULLIF(calls, 0), 1)                   AS disk_reads_per_call,
    round(shared_blks_hit::numeric / NULLIF(shared_blks_hit + shared_blks_read, 0) * 100, 1)
                                                                              AS cache_hit_pct,
    left(query, 120)                                                          AS query_snippet
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = 'marketplace')
  AND shared_blks_read > 0
ORDER BY disk_reads_per_call DESC
LIMIT 10;

-- 3. Queries com alta variância (possível parameter sniffing / plano instável)
SELECT
    calls,
    round(mean_exec_time::numeric, 2)   AS avg_ms,
    round(stddev_exec_time::numeric, 2) AS stddev_ms,
    round(stddev_exec_time / NULLIF(mean_exec_time, 0) * 100, 1) AS cv_pct,
    left(query, 120)                    AS query_snippet
FROM pg_stat_statements
WHERE dbid  = (SELECT oid FROM pg_database WHERE datname = 'marketplace')
  AND calls > 10
  AND mean_exec_time > 0
ORDER BY cv_pct DESC
LIMIT 10;
```

- [ ] **Step 3: Escrever 03-missing-indexes.sql**

```sql
-- OBJETIVO: encontrar tabelas com alto seq_scan — candidatas a novos índices
-- COMO USAR: executar queries de carga primeiro (05-08), depois rodar este script

-- 1. Tabelas com mais seq_scans e muitas rows lidas
SELECT
    schemaname,
    relname                                                             AS table_name,
    seq_scan,
    seq_tup_read,
    COALESCE(idx_scan, 0)                                              AS idx_scan,
    CASE WHEN seq_scan + COALESCE(idx_scan, 0) > 0
         THEN round(100.0 * COALESCE(idx_scan, 0)
                    / (seq_scan + COALESCE(idx_scan, 0)), 1)
         ELSE 0 END                                                    AS idx_scan_pct,
    n_live_tup                                                         AS live_rows,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||relname))   AS table_size
FROM pg_stat_user_tables
WHERE schemaname IN ('catalog','sales','social')
  AND seq_scan    > 0
ORDER BY seq_tup_read DESC
LIMIT 20;

-- 2. Colunas sem índice frequentemente filtradas (via pg_stats)
SELECT
    t.schemaname,
    t.relname,
    a.attname                                                          AS column_name,
    t.seq_scan,
    s.n_distinct,
    pg_size_pretty(pg_relation_size(t.schemaname||'.'||t.relname))    AS table_size
FROM pg_stat_user_tables t
JOIN pg_attribute a  ON a.attrelid = (t.schemaname||'.'||t.relname)::regclass
JOIN pg_stats s      ON s.tablename = t.relname AND s.attname = a.attname
WHERE t.schemaname IN ('catalog','sales','social')
  AND t.seq_scan   > 100
  AND a.attnum     > 0
  AND NOT a.attisdropped
  AND NOT EXISTS (
      SELECT 1 FROM pg_index i
      JOIN pg_attribute ia ON ia.attrelid = i.indrelid AND ia.attnum = ANY(i.indkey)
      WHERE i.indrelid = a.attrelid AND ia.attnum = a.attnum
  )
ORDER BY t.seq_scan DESC, t.relname, a.attnum
LIMIT 30;
```

- [ ] **Step 4: Escrever 04-vacuum-bloat.sql**

```sql
-- OBJETIVO: medir dead tuples, bloat e comportamento do autovacuum
-- COMO USAR: rodar UPDATE/DELETE em massa, depois rodar este script, depois VACUUM, comparar

-- 1. Dead tuples e histórico de autovacuum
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

-- 2. Gerar dead tuples para observar (rodar e depois comparar acima)
UPDATE catalog.products
SET stock_qty = stock_qty + 1
WHERE ctid IN (
    SELECT ctid FROM catalog.products ORDER BY random() LIMIT 50000
);

-- 3. Verificar dead tuples criados
SELECT relname, n_live_tup, n_dead_tup
FROM pg_stat_user_tables
WHERE relname = 'products';

-- 4. Forçar VACUUM e verificar limpeza
VACUUM ANALYZE catalog.products;

SELECT relname, n_live_tup, n_dead_tup
FROM pg_stat_user_tables
WHERE relname = 'products';
-- Esperado: n_dead_tup = 0 após VACUUM

-- 5. Estimativa de bloat por tabela
SELECT
    relname,
    pg_size_pretty(pg_relation_size(c.oid))       AS heap_size,
    pg_size_pretty(
        pg_total_relation_size(c.oid)
        - pg_relation_size(c.oid))                AS index_size,
    round(pg_relation_size(c.oid)::numeric
          / NULLIF(s.n_live_tup, 0), 0)           AS bytes_per_live_row
FROM pg_class c
JOIN pg_stat_user_tables s ON s.relname = c.relname
WHERE s.schemaname IN ('catalog','sales','social')
ORDER BY pg_relation_size(c.oid) DESC;
```

- [ ] **Step 5: Validar executando todos os scripts**

```bash
PSQL="psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace"
LABS=lab/kubernetes/labs/postgres/scripts/labs

for n in 01 02 03 04; do
  echo "=== LAB $n ==="
  $PSQL -f "$LABS/${n}-"*.sql 2>&1 | tail -5
done
```

Todos devem retornar resultados sem erros.

- [ ] **Step 6: Commit**

```bash
git add kubernetes/labs/postgres/scripts/labs/0{1,2,3,4}-*.sql
git commit -m "feat(postgres-lab): lab scripts diagnóstico 01-04 (activity, queries, missing-idx, vacuum)"
```

---

## Task 9: Lab scripts de features PG (05–08)

**Files:**
- Create: `lab/kubernetes/labs/postgres/scripts/labs/05-jsonb-ops.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/labs/06-partitioning.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/labs/07-full-text-search.sql`
- Create: `lab/kubernetes/labs/postgres/scripts/labs/08-index-types.sql`

**Interfaces:**
- Consumes: banco `marketplace` com indexes criados (Task 6)
- Produces: queries com EXPLAIN (ANALYZE, BUFFERS) que demonstram cada feature PG

- [ ] **Step 1: Escrever 05-jsonb-ops.sql**

```sql
-- OBJETIVO: demonstrar queries JSONB com GIN index e comparar com seq scan
-- PRÉ-REQUISITO: idx_products_attributes criado (04-indexes.sql)

-- 1. Containment (@>): deve usar GIN
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT id, name, price, attributes->>'color' AS color
FROM catalog.products
WHERE attributes @> '{"color": "preto"}';

-- 2. Key existence (?): deve usar GIN
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT count(*) FROM catalog.products
WHERE attributes ? 'voltage';

-- 3. Busca combinada JSONB + array (ambos com GIN)
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT id, name, attributes, tags
FROM catalog.products
WHERE attributes @> '{"voltage": "110v"}'
  AND tags @> ARRAY['promoção'];

-- 4. Comparar custo: seq scan vs GIN
SET enable_indexscan  = off;
SET enable_bitmapscan = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM catalog.products WHERE attributes @> '{"color": "preto"}';

SET enable_indexscan  = on;
SET enable_bitmapscan = on;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM catalog.products WHERE attributes @> '{"color": "preto"}';

-- 5. Agregação sobre campo JSONB
SELECT
    attributes->>'color'   AS color,
    count(*)               AS qty,
    round(avg(price), 2)   AS avg_price,
    round(min(price), 2)   AS min_price
FROM catalog.products
WHERE attributes ? 'color'
GROUP BY 1
ORDER BY 2 DESC;

-- 6. Atualização de campo JSONB com jsonb_set
UPDATE catalog.products
SET attributes = jsonb_set(attributes, '{promoted}', 'true')
WHERE attributes @> '{"color": "preto"}'
  AND price < 50.00
  AND NOT (attributes ? 'promoted');

SELECT count(*) FROM catalog.products WHERE attributes @> '{"promoted": true}';
```

- [ ] **Step 2: Escrever 06-partitioning.sql**

```sql
-- OBJETIVO: demonstrar partition pruning e estatísticas por partição

-- 1. Listar partições com tamanho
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

-- 2. Partition pruning: filtro em uma partição (1 de 8)
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*), round(avg(total), 2) AS avg_total
FROM sales.orders
WHERE created_at BETWEEN '2023-01-01' AND '2023-03-31';
-- Esperado: "Partitions: orders_2023_q1" — 7 partições excluídas

-- 3. Sem pruning: full scan das 8 partições
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM sales.orders WHERE total > 500;
-- Esperado: Append node com 8 filhos

-- 4. Cross-partition query com agregação
SELECT
    date_trunc('quarter', created_at)   AS quarter,
    count(*)                            AS orders,
    round(sum(total), 2)                AS revenue,
    round(avg(total), 2)                AS avg_order
FROM sales.orders
GROUP BY 1
ORDER BY 1;

-- 5. Verificar que pg_inherits registra partições
SELECT
    parent.relname   AS parent_table,
    child.relname    AS partition,
    pg_get_expr(child.relpartbound, child.oid) AS bound
FROM pg_inherits
JOIN pg_class parent ON pg_inherits.inhparent = parent.oid
JOIN pg_class child  ON pg_inherits.inhrelid  = child.oid
WHERE parent.relname = 'orders'
ORDER BY child.relname;
```

- [ ] **Step 3: Escrever 07-full-text-search.sql**

```sql
-- OBJETIVO: demonstrar tsvector, tsquery, ranking e highlight

-- 1. Busca simples (usa GIN idx_products_fts)
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, name, ts_rank(search_vector, q) AS rank
FROM catalog.products, to_tsquery('portuguese', 'produto') q
WHERE search_vector @@ q
ORDER BY rank DESC
LIMIT 20;

-- 2. Busca multi-termo AND
SELECT id, name, ts_rank(search_vector, q) AS rank
FROM catalog.products, to_tsquery('portuguese', 'produto & qualidade') q
WHERE search_vector @@ q
ORDER BY rank DESC
LIMIT 10;

-- 3. Linguagem natural (plainto_tsquery)
SELECT id, name, ts_rank(search_vector, q) AS rank
FROM catalog.products,
     plainto_tsquery('portuguese', 'produto de qualidade garantida') q
WHERE search_vector @@ q
ORDER BY rank DESC
LIMIT 10;

-- 4. Highlight de termos encontrados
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

-- 5. Full-text em reviews com GIN
EXPLAIN (ANALYZE, BUFFERS)
SELECT r.id, r.rating, ts_rank(r.body_tsv, q) AS rank, r.body
FROM social.reviews r,
     plainto_tsquery('portuguese', 'excelente recomendo') q
WHERE r.body_tsv @@ q
ORDER BY rank DESC
LIMIT 10;

-- 6. Frequência de termos (diagnóstico de dicionário)
SELECT word, ndoc, nentry
FROM ts_stat('SELECT body_tsv FROM social.reviews')
ORDER BY nentry DESC
LIMIT 20;
```

- [ ] **Step 4: Escrever 08-index-types.sql**

```sql
-- OBJETIVO: comparar tamanho e custo de BTree vs GIN vs BRIN vs GiST

-- 1. Tamanho de todos os índices do banco marketplace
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

-- 2. BRIN real vs hipotético BTree em order_events
SELECT
    'BRIN (pages_per_range=128)' AS index_type,
    pg_size_pretty(pg_relation_size('sales.idx_order_events_brin')) AS size,
    pg_size_pretty(pg_relation_size('sales.order_events'))          AS table_size;

-- Criar BTree temporário para comparação (pode levar 2-3 min):
-- CREATE INDEX idx_oe_btree_temp ON sales.order_events (occurred_at);
-- SELECT pg_size_pretty(pg_relation_size('sales.idx_oe_btree_temp'));
-- DROP INDEX sales.idx_oe_btree_temp;

-- 3. GIN em array — comparar com e sem índice
SET enable_indexscan  = off;
SET enable_bitmapscan = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM catalog.products WHERE tags @> ARRAY['promoção'];

SET enable_indexscan  = on;
SET enable_bitmapscan = on;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM catalog.products WHERE tags @> ARRAY['promoção'];

-- 4. GiST trigram similarity search
SELECT name, similarity(name, 'Produto 1000') AS sim
FROM catalog.products
WHERE name % 'Produto 1000'
ORDER BY sim DESC
LIMIT 10;

-- 5. BTree parcial: filtro em orders ativas (~30% dos dados)
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM sales.orders
WHERE status IN ('pending', 'confirmed', 'shipped')
  AND customer_id = (SELECT customer_id FROM sales.orders LIMIT 1);
-- Esperado: usa idx_orders_active (partial BTree)

-- 6. Uso de índices por tabela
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
```

- [ ] **Step 5: Validar executando todos os scripts de feature**

```bash
PSQL="psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace"
LABS=lab/kubernetes/labs/postgres/scripts/labs

for n in 05 06 07 08; do
  echo "=== LAB $n ==="
  $PSQL -f "$LABS/${n}-"*.sql 2>&1 | grep -E "QUERY PLAN|rows=|Index|Seq Scan|Bitmap|ERROR" | head -10
  echo
done
```

Todos devem mostrar planos com Index Scan / Bitmap Index Scan nos scripts 05, 07, 08, e partition pruning no 06.

- [ ] **Step 6: Commit final**

```bash
git add kubernetes/labs/postgres/scripts/labs/0{5,6,7,8}-*.sql
git commit -m "feat(postgres-lab): lab scripts features PG 05-08 (JSONB, partitioning, FTS, index-types)"
```

---

## Critérios de Aceitação

```bash
PSQL="psql -h 172.18.0.1 -p 30432 -U labadmin -d marketplace"

# 1. Contagens finais
$PSQL -c "
SELECT schemaname, relname, n_live_tup AS rows
FROM pg_stat_user_tables
WHERE schemaname IN ('catalog','sales','social')
ORDER BY n_live_tup DESC;"

# 2. GIN em JSONB → Index Scan
$PSQL -c "EXPLAIN SELECT count(*) FROM catalog.products
          WHERE attributes @> '{\"color\": \"preto\"}';" | grep -i "index"

# 3. Partition pruning → 1 partição
$PSQL -c "EXPLAIN SELECT count(*) FROM sales.orders
          WHERE created_at BETWEEN '2023-01-01' AND '2023-03-31';" | grep -i "partition\|2023_q1"

# 4. BRIN < 1% da tabela
$PSQL -c "SELECT
    pg_size_pretty(pg_relation_size('sales.order_events')) AS table,
    pg_size_pretty(pg_relation_size('sales.idx_order_events_brin')) AS brin,
    round(pg_relation_size('sales.idx_order_events_brin')::numeric
          / pg_relation_size('sales.order_events') * 100, 2) AS pct;"

# 5. Lab scripts sem erros
for n in 01 02 03 04 05 06 07 08; do
  echo -n "lab $n: "
  $PSQL -f "lab/kubernetes/labs/postgres/scripts/labs/${n}-"*.sql > /dev/null 2>&1 \
    && echo "OK" || echo "ERRO"
done
```
