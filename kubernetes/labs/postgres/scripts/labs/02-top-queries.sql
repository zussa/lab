-- OBJETIVO: identificar top queries por CPU, I/O e calls (pg_stat_statements)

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

SELECT
    calls,
    round(mean_exec_time::numeric, 2)                                         AS avg_ms,
    round(shared_blks_read::numeric / NULLIF(calls, 0), 1)                   AS disk_reads_per_call,
    round(shared_blks_hit::numeric / NULLIF(shared_blks_hit + shared_blks_read, 0) * 100, 1) AS cache_hit_pct,
    left(query, 120)                                                          AS query_snippet
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = 'marketplace')
  AND shared_blks_read > 0
ORDER BY disk_reads_per_call DESC
LIMIT 10;

SELECT
    calls,
    round(mean_exec_time::numeric, 2)   AS avg_ms,
    round(stddev_exec_time::numeric, 2) AS stddev_ms,
    round((stddev_exec_time / NULLIF(mean_exec_time, 0) * 100)::numeric, 1) AS cv_pct,
    left(query, 120)                    AS query_snippet
FROM pg_stat_statements
WHERE dbid  = (SELECT oid FROM pg_database WHERE datname = 'marketplace')
  AND calls > 10
  AND mean_exec_time > 0
ORDER BY cv_pct DESC
LIMIT 10;
