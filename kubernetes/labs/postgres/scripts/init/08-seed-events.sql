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
    timestamp '2023-01-01'
        + floor((i - 1)::numeric / 20000000 * 730)::int * interval '1 day'
        + (i % 86400) * interval '1 second'
FROM generate_series(1, 20000000) i;

DO $$ BEGIN
  RAISE NOTICE 'order_events: %', (SELECT count(*) FROM sales.order_events);
END $$;
