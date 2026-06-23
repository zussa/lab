-- OBJETIVO: encontrar tabelas com alto seq_scan — candidatas a novos índices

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
