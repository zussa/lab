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
