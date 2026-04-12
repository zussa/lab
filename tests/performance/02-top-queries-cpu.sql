/*
  02-top-queries-cpu.sql
  ─────────────────────────────────────────────────────────────────────────────
  Top 20 queries por CPU via DMVs (plan cache) e via Query Store.
  O plan cache é volátil (limpo no restart). Query Store é persistente.
  ─────────────────────────────────────────────────────────────────────────────
*/

-- ── 1. Top CPU – Plan Cache (toda a instância) ──────────────────────────────
SELECT TOP 20
    qs.total_worker_time / 1000               AS [CPU Total (ms)],
    qs.execution_count                        AS [Execuções],
    qs.total_worker_time / qs.execution_count / 1000
                                              AS [CPU Média (ms)],
    qs.total_elapsed_time / qs.execution_count / 1000
                                              AS [Elapsed Média (ms)],
    qs.total_logical_reads / qs.execution_count
                                              AS [Reads Médios],
    qs.creation_time                          AS [Compilado em],
    DB_NAME(qp.dbid)                          AS [Database],
    SUBSTRING(st.text,
        (qs.statement_start_offset/2)+1,
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(st.text)
          ELSE qs.statement_end_offset END - qs.statement_start_offset)/2)+1
    )                                         AS [SQL],
    qp.query_plan                             AS [Plano XML]
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle)   st
CROSS APPLY sys.dm_exec_query_plan(qs.plan_handle) qp
ORDER BY qs.total_worker_time DESC;


-- ── 2. Top CPU – Query Store (WideWorldImporters) ───────────────────────────
-- Requer Query Store habilitado no banco (habilitado por padrão no SQL 2022+)
USE [WideWorldImporters];
GO

SELECT TOP 20
    q.query_id,
    qt.query_sql_text                                         AS [SQL],
    CAST(rs.avg_cpu_time   / 1000.0 AS DECIMAL(14,2))        AS [CPU Média (ms)],
    CAST(rs.avg_duration   / 1000.0 AS DECIMAL(14,2))        AS [Duração Média (ms)],
    rs.count_executions                                       AS [Execuções],
    CAST(rs.avg_logical_io_reads AS DECIMAL(14,0))            AS [Reads Médios],
    p.plan_id
FROM sys.query_store_query         q
JOIN sys.query_store_query_text   qt ON qt.query_text_id = q.query_text_id
JOIN sys.query_store_plan          p  ON p.query_id       = q.query_id
JOIN sys.query_store_runtime_stats rs ON rs.plan_id       = p.plan_id
ORDER BY rs.avg_cpu_time DESC;
