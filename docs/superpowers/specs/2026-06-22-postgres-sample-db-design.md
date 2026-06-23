# MarketplaceH1 — PostgreSQL Sample Database Design

**Date:** 2026-06-22  
**Status:** Approved  
**Target:** k8s `labs-postgres` namespace, PostgreSQL deployment  

## Objetivo

Criar um banco de dados de exemplo de e-commerce (`marketplace`) no lab k8s PostgreSQL que sirva como ambiente para:
- Testes de performance (EXPLAIN ANALYZE, index scans, partition pruning)
- Validação de features exclusivas do PostgreSQL (JSONB, arrays, particionamento declarativo, BRIN, GIN, full-text search)
- Lab scripts para diagnóstico DBA (equivalente ao `tests/performance/` do lab SQL Server)

O banco `labdb` existente é preservado intacto.

---

## Schema Design

### Banco: `marketplace`

Três schemas, cada um expondo uma camada diferente de features PG.

### `catalog` schema

| Tabela | Linhas alvo | Feature PG principal |
|---|---|---|
| `sellers` | 5.000 | `metadata JSONB`, `regions TEXT[]` |
| `categories` | 500 | hierarquia via `parent_id`, CTE recursiva |
| `products` | 500.000 | `attributes JSONB`, `tags TEXT[]`, `search_vector TSVECTOR GENERATED STORED` |

**DDL relevante:**
```sql
CREATE TABLE catalog.products (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    seller_id    UUID NOT NULL REFERENCES catalog.sellers(id),
    category_id  INT  NOT NULL REFERENCES catalog.categories(id),
    name         TEXT NOT NULL,
    description  TEXT,
    attributes   JSONB NOT NULL DEFAULT '{}',
    tags         TEXT[] NOT NULL DEFAULT '{}',
    price        NUMERIC(12,2) NOT NULL,
    stock_qty    INT NOT NULL DEFAULT 0,
    search_vector TSVECTOR GENERATED ALWAYS AS (
        to_tsvector('portuguese', name || ' ' || coalesce(description, ''))
    ) STORED,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
```

### `sales` schema

| Tabela | Linhas alvo | Feature PG principal |
|---|---|---|
| `customers` | 200.000 | `address JSONB`, `preferences JSONB` |
| `orders` | 15.000.000 | `PARTITION BY RANGE(created_at)`, 8 partições trimestrais |
| `order_items` | 30.000.000 | chave composta com `created_at` para herdar partição |
| `order_events` | 20.000.000 | append-only, `BRIN` em `occurred_at`, `payload JSONB` |

**Particionamento de `orders`:**
```sql
CREATE TABLE sales.orders (
    id          UUID NOT NULL DEFAULT gen_random_uuid(),
    customer_id UUID NOT NULL,
    seller_id   UUID NOT NULL,
    status      TEXT NOT NULL CHECK (status IN ('pending','confirmed','shipped','delivered','cancelled')),
    total       NUMERIC(12,2) NOT NULL,
    metadata    JSONB NOT NULL DEFAULT '{}',
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

-- 8 partições: 2023-Q1 a 2024-Q4
CREATE TABLE sales.orders_2023_q1 PARTITION OF sales.orders
    FOR VALUES FROM ('2023-01-01') TO ('2023-04-01');
-- ... demais trimestres
```

### `social` schema

| Tabela | Linhas alvo | Feature PG principal |
|---|---|---|
| `reviews` | 2.000.000 | `body_tsv TSVECTOR GENERATED STORED`, `helpful_votes INT[]` |

**Total: ~67M linhas.**

---

## Seed Strategy

Toda a geração de dados via `generate_series` dentro do próprio PostgreSQL — sem dependência externa.

**Princípios:**
- Dados semanticamente coerentes: atributos JSONB variam por categoria de produto
- Orders distribuídas uniformemente pelos 8 trimestres
- Seed por partição sequencial para não pressionar autovacuum durante a carga
- Índices criados **após** o seed (DDL → seed → indexes)

**Ordem de execução (`run-all.sh`):**
```
00-create-db.sql       criar banco, extensões (pg_trgm, pg_stat_statements, pg_buffercache)
01-schema-catalog.sql  DDL catalog.*
02-schema-sales.sql    DDL sales.* + 8 partições trimestrais
03-schema-social.sql   DDL social.*
05-seed-reference.sql  sellers (5K), categories (500)
06-seed-catalog.sql    products (500K)
07-seed-sales.sql      customers (200K), orders (15M), order_items (30M)
08-seed-events.sql     order_events (20M)
09-seed-social.sql     reviews (2M)
04-indexes.sql         todos os índices (GIN, BRIN, BTree parciais, GiST)
```

**Tempo estimado:** 15–25 min no pod k8s.  
O k8s Job tem `activeDeadlineSeconds: 3600`.

---

## Index Strategy

### GIN — estruturas não-escalares

| Tabela | Coluna | Operadores cobertos |
|---|---|---|
| `products` | `attributes JSONB` | `@>`, `?`, `?&` |
| `products` | `tags TEXT[]` | `@>`, `&&`, `= ANY()` |
| `products` | `search_vector TSVECTOR` | `@@` |
| `reviews` | `body_tsv TSVECTOR` | `@@` |
| `sellers` | `regions TEXT[]` | `@>` |

### BRIN — colunas monotonicamente crescentes

| Tabela | Coluna | Razão |
|---|---|---|
| `order_events` | `occurred_at` | append-only, correlação física próxima de 100% |
| `orders` (por partição) | `created_at` | inserção é sequential dentro da partição |

### BTree parciais — filtros seletivos

```sql
-- Pedidos ativos (~20% dos dados)
CREATE INDEX ON sales.orders (customer_id, created_at)
    WHERE status IN ('pending', 'confirmed', 'shipped');

-- Reviews sem votos úteis
CREATE INDEX ON social.reviews (product_id)
    WHERE array_length(helpful_votes, 1) IS NULL;
```

### GiST — similarity search

```sql
CREATE INDEX ON catalog.products USING gist (name gist_trgm_ops);
```

---

## Lab Scripts

```
lab/kubernetes/labs/postgres/
├── manifests/
│   ├── init-configmap.yaml     # monta os SQLs no pod via ConfigMap
│   └── init-job.yaml           # Job k8s que executa run-all.sh
└── scripts/
    ├── init/
    │   ├── 00-create-db.sql
    │   ├── 01-schema-catalog.sql
    │   ├── 02-schema-sales.sql
    │   ├── 03-schema-social.sql
    │   ├── 04-indexes.sql
    │   ├── 05-seed-reference.sql
    │   ├── 06-seed-catalog.sql
    │   ├── 07-seed-sales.sql
    │   ├── 08-seed-events.sql
    │   ├── 09-seed-social.sql
    │   └── run-all.sh
    └── labs/
        ├── 01-pg-stat-activity.sql    # sessions, locks, wait events
        ├── 02-top-queries.sql         # pg_stat_statements: CPU, I/O, calls
        ├── 03-missing-indexes.sql     # seq scans em tabelas grandes
        ├── 04-vacuum-bloat.sql        # dead tuples, bloat, autovacuum history
        ├── 05-jsonb-ops.sql           # queries JSONB com/sem GIN, EXPLAIN comparison
        ├── 06-partitioning.sql        # partition pruning, pg_inherits, partition stats
        ├── 07-full-text-search.sql    # tsvector, tsquery, ranking, highlight
        └── 08-index-types.sql         # BTree vs GIN vs BRIN vs GiST size + perf
```

**Estrutura padrão de cada lab script:**
```sql
-- OBJETIVO: <o que este lab demonstra>
-- PRÉ-REQUISITO: banco marketplace seedado
-- COMO USAR: executar via psql, WhoDB ou pgAdmin

-- Seção 1: diagnóstico atual
-- Seção 2: query/operação de interesse
-- Seção 3: EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
-- Seção 4: comparação antes/depois ou alternativa
```

---

## Delivery

### k8s Job

```bash
# Aplicar manifests (ConfigMap + Job)
kubectl apply -f lab/kubernetes/labs/postgres/manifests/

# Acompanhar progresso
kubectl logs -f job/marketplace-init -n labs-postgres

# Re-rodar seed (deletar job e reaplicar)
kubectl delete job marketplace-init -n labs-postgres
kubectl apply -f lab/kubernetes/labs/postgres/manifests/init-job.yaml
```

### Conexão após seed

| Parâmetro | Valor |
|---|---|
| Host (Docker) | `172.18.0.1` |
| Port | `30432` |
| User | `labadmin` |
| Database | `marketplace` |

### Scripts manuais

Executados via WhoDB, pgAdmin (NodePort 30580) ou psql direto no pod:
```bash
kubectl exec -it deployment/postgres -n labs-postgres -- \
    psql -U labadmin -d marketplace -f /path/to/lab.sql
```

---

## Extensões necessárias

| Extensão | Uso |
|---|---|
| `pg_trgm` | similarity search, GiST index em nome de produto |
| `pg_stat_statements` | lab 02-top-queries.sql |
| `pg_buffercache` | lab de buffer pool (opcional) |

Todas disponíveis no `postgres:16` (imagem atual do lab).

---

## Critérios de aceitação

- [ ] `marketplace` database criado com 3 schemas e ~67M linhas
- [ ] k8s Job roda idempotente (`IF NOT EXISTS` em todas as DDLs)
- [ ] `EXPLAIN (ANALYZE, BUFFERS)` em query JSONB mostra Index Scan via GIN
- [ ] `EXPLAIN` em query de `orders` com filtro de data mostra partition pruning (7 de 8 partições excluídas)
- [ ] BRIN em `order_events` ocupa < 1% do tamanho de um BTree equivalente
- [ ] Lab scripts `01` a `08` retornam resultados sem erros
- [ ] WhoDB consegue conectar em `marketplace` via `172.18.0.1:30432`
