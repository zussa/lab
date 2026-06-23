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
