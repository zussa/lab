/*
  Módulo 10 – Query Processing Pipeline
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: optimizer, estatísticas, plan cache, CE, parameter sniffing.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 10.1: Top 20 queries por CPU total (worker time) ───────────────
SELECT TOP 20
    qs.execution_count,
    qs.total_worker_time / 1000.0      AS [Total CPU ms],
    qs.total_worker_time / qs.execution_count / 1000.0 AS [Avg CPU ms],
    qs.total_logical_reads,
    qs.total_logical_reads / qs.execution_count AS [Avg Reads],
    qs.total_elapsed_time / 1000.0     AS [Total Elapsed ms],
    qs.last_execution_time,
    SUBSTRING(qt.text, qs.statement_start_offset/2 + 1,
        ((CASE qs.statement_end_offset
              WHEN -1 THEN DATALENGTH(qt.text)
              ELSE qs.statement_end_offset
          END - qs.statement_start_offset) / 2) + 1) AS [SQL],
    qp.query_plan
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle)   qt
CROSS APPLY sys.dm_exec_query_plan(qs.plan_handle) qp
ORDER BY qs.total_worker_time DESC;


-- ── Bloco 10.2: Plan cache size por tipo ─────────────────────────────────
SELECT
    objtype,
    COUNT(*)                              AS [Plans],
    SUM(size_in_bytes) / 1024.0 / 1024    AS [Cache MB],
    AVG(usecounts)                        AS [Avg Uses]
FROM sys.dm_exec_cached_plans
GROUP BY objtype
ORDER BY SUM(size_in_bytes) DESC;


-- ── Bloco 10.3: Planos com possível discrepância de cardinalidade ────────
-- Procura por loop joins com muitas execuções (red flag para Estimated << Actual)
SELECT TOP 20
    qs.execution_count,
    qs.total_logical_reads / qs.execution_count AS [Avg Reads],
    qs.total_worker_time / qs.execution_count   AS [Avg CPU us],
    SUBSTRING(qt.text, qs.statement_start_offset/2 + 1,
        ((CASE qs.statement_end_offset
              WHEN -1 THEN DATALENGTH(qt.text)
              ELSE qs.statement_end_offset
          END - qs.statement_start_offset) / 2) + 1) AS [SQL]
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle)    qt
CROSS APPLY sys.dm_exec_query_plan(qs.plan_handle) qp
WHERE CAST(qp.query_plan AS NVARCHAR(MAX)) LIKE '%PhysicalOp="Nested Loops"%'
  AND qs.execution_count > 10
ORDER BY qs.total_logical_reads DESC;


-- ── Bloco 10.4: Estatísticas de um índice conhecido ──────────────────────
-- DBCC SHOW_STATISTICS retorna 3 result sets:
--   1) Header: rows, sampled, updated, density
--   2) Density vector
--   3) Histogram (até 200 steps)
DBCC SHOW_STATISTICS('Sales.Orders', 'PK_Sales_Orders');
GO


-- ── Bloco 10.5: Lista de estatísticas com idade ──────────────────────────
SELECT
    OBJECT_NAME(s.object_id)              AS [Tabela],
    s.name                                AS [Stat],
    s.auto_created,
    s.user_created,
    sp.last_updated,
    sp.rows                               AS [Rows],
    sp.rows_sampled,
    sp.steps,
    sp.modification_counter,
    CAST(100.0 * sp.modification_counter / NULLIF(sp.rows, 0) AS DECIMAL(5,2)) AS [% Modified]
FROM sys.stats s
CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) sp
WHERE s.object_id IN (
    OBJECT_ID('Sales.Orders'),
    OBJECT_ID('Sales.OrderLines'),
    OBJECT_ID('Sales.Customers')
)
ORDER BY sp.last_updated DESC;


-- ── Bloco 10.6: Cardinality Estimator em uso ─────────────────────────────
SELECT
    name                                AS [Database],
    compatibility_level                 AS [Compat Level],
    CASE
        WHEN compatibility_level >= 200 THEN 'CE 200 (2025+)'
        WHEN compatibility_level >= 160 THEN 'CE 160 (2022)'
        WHEN compatibility_level >= 150 THEN 'CE 150 (2019)'
        WHEN compatibility_level >= 140 THEN 'CE 140 (2017)'
        WHEN compatibility_level >= 130 THEN 'CE 130 (2016)'
        WHEN compatibility_level >= 120 THEN 'CE 120 (2014, novo)'
        ELSE                                 'CE 70 (legacy)'
    END                                 AS [CE em uso]
FROM sys.databases
WHERE database_id > 4
ORDER BY name;


-- ── Bloco 10.7: Database-scoped configuration (relevant ao CE) ──────────
SELECT
    configuration_id,
    name,
    value,
    value_for_secondary,
    is_value_default
FROM sys.database_scoped_configurations
WHERE name IN (
    'LEGACY_CARDINALITY_ESTIMATION',
    'PARAMETER_SNIFFING',
    'QUERY_OPTIMIZER_HOTFIXES',
    'MAXDOP'
);


-- ── Bloco 10.8: Demo controlado de parameter sniffing ────────────────────
-- Criar proc, executar com parâmetro raro (cacheia plano para raro),
-- depois executar com parâmetro comum (plano ruim para o caso comum)

IF OBJECT_ID('dbo.GetOrdersByCustomer','P') IS NOT NULL
    DROP PROCEDURE dbo.GetOrdersByCustomer;
GO

CREATE PROCEDURE dbo.GetOrdersByCustomer
    @CustomerID INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT OrderID, OrderDate, ContactPersonID
    FROM Sales.Orders
    WHERE CustomerID = @CustomerID;
END;
GO

-- Limpar plan cache para a demo (NÃO RODAR EM PRODUÇÃO)
DBCC FREEPROCCACHE;
GO

-- Primeira execução: customer "raro" (poucas orders)
SET STATISTICS IO ON;
EXEC dbo.GetOrdersByCustomer @CustomerID = 1;  -- exemplo de customer "raro"

-- Segunda execução: customer "comum" (muitas orders) — reusa o mesmo plano
EXEC dbo.GetOrdersByCustomer @CustomerID = 832;  -- exemplo de customer "comum"
SET STATISTICS IO OFF;
GO

-- Comparar planos no SSMS — ambos usam o plano otimizado para customer raro,
-- mesmo que catastrófico para customer comum.

-- Mitigação 1: OPTION (RECOMPILE)
ALTER PROCEDURE dbo.GetOrdersByCustomer
    @CustomerID INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT OrderID, OrderDate, ContactPersonID
    FROM Sales.Orders
    WHERE CustomerID = @CustomerID
    OPTION (RECOMPILE);
END;
GO

-- Cleanup
DROP PROCEDURE dbo.GetOrdersByCustomer;
GO


-- ── Bloco 10.9: Compile/Recompile counters ───────────────────────────────
SELECT
    cntr_value AS [Valor]
FROM sys.dm_os_performance_counters
WHERE counter_name IN ('SQL Compilations/sec', 'SQL Re-Compilations/sec', 'Batch Requests/sec')
  AND object_name LIKE '%SQL Statistics%';


-- ── Bloco 10.10: Query Store status (caso ativo) ─────────────────────────
SELECT
    name,
    is_query_store_on,
    desired_state_desc,
    actual_state_desc,
    current_storage_size_mb,
    max_storage_size_mb,
    last_backup_starts_with_query_store_clean
FROM sys.databases d
LEFT JOIN sys.database_query_store_options qso ON 1=1   -- per-DB; idealmente USE db; SELECT...
WHERE database_id > 4;

-- Para um DB específico:
USE WideWorldImporters;
SELECT * FROM sys.database_query_store_options;
GO
