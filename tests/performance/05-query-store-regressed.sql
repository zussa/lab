/*
  05-query-store-regressed.sql
  ─────────────────────────────────────────────────────────────────────────────
  Identifica queries com regressão de plano no Query Store.
  "Regressão" = plano mais recente é significativamente pior que o anterior.
  Pré-requisito: Query Store habilitado no banco-alvo.
  ─────────────────────────────────────────────────────────────────────────────
*/
USE [WideWorldImporters];
GO

-- ── 1. Queries com múltiplos planos e variação de CPU ──────────────────────
SELECT
    q.query_id,
    COUNT(DISTINCT p.plan_id)                                  AS [Qtd Planos],
    MIN(rs.avg_cpu_time)   / 1000.0                            AS [CPU Melhor (ms)],
    MAX(rs.avg_cpu_time)   / 1000.0                            AS [CPU Pior (ms)],
    CAST((MAX(rs.avg_cpu_time) - MIN(rs.avg_cpu_time))
         * 100.0 / NULLIF(MIN(rs.avg_cpu_time), 0)
    AS DECIMAL(8,1))                                           AS [Regressão %],
    SUM(rs.count_executions)                                   AS [Total Execuções],
    qt.query_sql_text                                          AS [SQL]
FROM sys.query_store_query          q
JOIN sys.query_store_query_text    qt ON qt.query_text_id = q.query_text_id
JOIN sys.query_store_plan           p  ON p.query_id       = q.query_id
JOIN sys.query_store_runtime_stats rs ON rs.plan_id        = p.plan_id
GROUP BY q.query_id, qt.query_sql_text
HAVING COUNT(DISTINCT p.plan_id) > 1
   AND MAX(rs.avg_cpu_time) > MIN(rs.avg_cpu_time) * 2  -- pior 2x+ que o melhor
ORDER BY [Regressão %] DESC;


-- ── 2. Forçar plano mais performático (substitua os IDs) ───────────────────
/*
  -- Verifique o query_id e plan_id do plano bom na query acima, depois:
  EXEC sys.sp_query_store_force_plan
      @query_id = <query_id>,
      @plan_id  = <plan_id_do_plano_bom>;

  -- Para desfazer:
  EXEC sys.sp_query_store_unforce_plan
      @query_id = <query_id>,
      @plan_id  = <plan_id>;
*/


-- ── 3. Estado atual do Query Store no banco ────────────────────────────────
SELECT
    desired_state_desc,
    actual_state_desc,
    readonly_reason,
    current_storage_size_mb,
    max_storage_size_mb,
    query_capture_mode_desc,
    size_based_cleanup_mode_desc
FROM sys.database_query_store_options;
