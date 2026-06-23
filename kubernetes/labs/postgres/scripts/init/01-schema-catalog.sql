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
