/*
  04-parameter-sniffing.sql
  ─────────────────────────────────────────────────────────────────────────────
  Detecta SPs e queries com alta variação de performance entre execuções —
  sinal clássico de parameter sniffing.
  Métrica: max_worker_time / min_worker_time  (razão > 10x = candidato)
  ─────────────────────────────────────────────────────────────────────────────
*/

-- ── 1. SPs com maior variação de CPU ───────────────────────────────────────
SELECT TOP 20
    DB_NAME(ps.database_id)                          AS [Database],
    OBJECT_NAME(ps.object_id, ps.database_id)        AS [Procedure],
    ps.execution_count,
    ps.total_worker_time / 1000                      AS [CPU Total (ms)],
    ps.min_worker_time   / 1000                      AS [CPU Min (ms)],
    ps.max_worker_time   / 1000                      AS [CPU Max (ms)],
    CASE WHEN ps.min_worker_time = 0 THEN NULL
         ELSE CAST(ps.max_worker_time * 1.0
                 / ps.min_worker_time AS DECIMAL(10,1))
    END                                              AS [Razão Max/Min],
    ps.min_logical_reads,
    ps.max_logical_reads,
    ps.cached_time                                   AS [Plano em Cache Desde]
FROM sys.dm_exec_procedure_stats ps
WHERE ps.execution_count > 5
  AND ps.min_worker_time > 0
ORDER BY [Razão Max/Min] DESC;


-- ── 2. Queries ad-hoc com variação extrema (plan cache) ────────────────────
SELECT TOP 20
    qs.execution_count,
    qs.min_worker_time   / 1000  AS [CPU Min (ms)],
    qs.max_worker_time   / 1000  AS [CPU Max (ms)],
    CASE WHEN qs.min_worker_time = 0 THEN NULL
         ELSE CAST(qs.max_worker_time * 1.0
                 / qs.min_worker_time AS DECIMAL(10,1))
    END                          AS [Razão Max/Min],
    qs.min_logical_reads,
    qs.max_logical_reads,
    SUBSTRING(st.text,
        (qs.statement_start_offset/2)+1,
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(st.text)
          ELSE qs.statement_end_offset END - qs.statement_start_offset)/2)+1
    )                            AS [SQL]
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
WHERE qs.execution_count > 3
  AND qs.min_worker_time > 0
ORDER BY [Razão Max/Min] DESC;
