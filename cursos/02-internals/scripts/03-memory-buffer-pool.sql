/*
  Módulo 3 – Memory Architecture
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: memory clerks, buffer pool, plan cache bloat, memory grants.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 3.1: Top memory clerks ──────────────────────────────────────────
SELECT TOP 20
    type                                              AS [Clerk Type],
    name                                              AS [Clerk Name],
    memory_node_id                                    AS [NUMA Node],
    pages_kb / 1024.0                                 AS [Pages MB],
    virtual_memory_reserved_kb / 1024.0               AS [VRES MB],
    virtual_memory_committed_kb / 1024.0              AS [VCOM MB],
    awe_allocated_kb / 1024.0                         AS [AWE MB]
FROM sys.dm_os_memory_clerks
ORDER BY (pages_kb + virtual_memory_committed_kb) DESC;


-- ── Bloco 3.2: Buffer Pool por database ──────────────────────────────────
SELECT
    DB_NAME(database_id)                              AS [Database],
    COUNT_BIG(*) * 8 / 1024.0                         AS [Buffer Pool MB],
    COUNT_BIG(*)                                      AS [Páginas em cache],
    SUM(CAST(is_modified AS BIGINT))                  AS [Páginas Dirty]
FROM sys.dm_os_buffer_descriptors
WHERE database_id <> 32767                            -- exclui ResourceDB
GROUP BY database_id
ORDER BY COUNT_BIG(*) DESC;


-- ── Bloco 3.3: PLE (Page Life Expectancy) por NUMA node ──────────────────
-- Mito: PLE > 300 é OK. Realidade: depende do tamanho do buffer pool.
-- Fórmula moderna: PLE saudável ≈ (BufferPool GB / 4) * 300
SELECT
    object_name,
    counter_name,
    instance_name                                     AS [NUMA Node],
    cntr_value                                        AS [PLE Segundos]
FROM sys.dm_os_performance_counters
WHERE counter_name = 'Page life expectancy'
ORDER BY instance_name;


-- ── Bloco 3.4: Plan cache — uso por tipo ─────────────────────────────────
SELECT
    cacheobjtype,
    objtype,
    COUNT(*)                                          AS [Plans],
    SUM(size_in_bytes) / 1024 / 1024                  AS [Cache MB],
    AVG(usecounts)                                    AS [Avg Uses],
    SUM(CASE WHEN usecounts = 1 THEN 1 ELSE 0 END)    AS [Single-use plans]
FROM sys.dm_exec_cached_plans
GROUP BY cacheobjtype, objtype
ORDER BY SUM(size_in_bytes) DESC;


-- ── Bloco 3.5: Plan cache bloat (single-use ad hoc) ──────────────────────
-- Se Single-use MB > 1000 → considerar optimize for ad hoc workloads = ON
SELECT
    SUM(CASE WHEN usecounts = 1 THEN size_in_bytes ELSE 0 END) / 1024.0 / 1024 AS [Single-use MB],
    SUM(CASE WHEN usecounts > 1 THEN size_in_bytes ELSE 0 END) / 1024.0 / 1024 AS [Reused MB],
    SUM(size_in_bytes) / 1024.0 / 1024                                         AS [Total Cache MB]
FROM sys.dm_exec_cached_plans
WHERE cacheobjtype = 'Compiled Plan'
  AND objtype IN ('Adhoc','Prepared');


-- ── Bloco 3.6: Memory grants ativos ──────────────────────────────────────
SELECT
    mg.session_id,
    mg.request_id,
    mg.scheduler_id,
    mg.requested_memory_kb / 1024.0                   AS [Requested MB],
    mg.granted_memory_kb   / 1024.0                   AS [Granted MB],
    mg.used_memory_kb      / 1024.0                   AS [Used MB],
    mg.ideal_memory_kb     / 1024.0                   AS [Ideal MB],
    mg.required_memory_kb  / 1024.0                   AS [Required MB],
    mg.query_cost                                     AS [Cost],
    mg.timeout_sec,
    mg.grant_time,
    mg.wait_time_ms,
    DB_NAME(r.database_id)                            AS [DB],
    LEFT(qt.text, 100)                                AS [Query (parcial)]
FROM sys.dm_exec_query_memory_grants mg
LEFT JOIN sys.dm_exec_requests r ON r.session_id = mg.session_id
OUTER APPLY sys.dm_exec_sql_text(mg.sql_handle) qt
ORDER BY mg.requested_memory_kb DESC;


-- ── Bloco 3.7: Resource semaphores (estado da fila de grants) ────────────
SELECT
    resource_semaphore_id,
    target_memory_kb / 1024.0                         AS [Target MB],
    max_target_memory_kb / 1024.0                     AS [Max Target MB],
    total_memory_kb / 1024.0                          AS [Total Reserved MB],
    available_memory_kb / 1024.0                      AS [Available MB],
    granted_memory_kb / 1024.0                        AS [Granted MB],
    used_memory_kb / 1024.0                           AS [Used MB],
    grantee_count                                     AS [Active Grants],
    waiter_count                                      AS [Waiters],
    timeout_error_count,
    forced_grant_count
FROM sys.dm_exec_query_resource_semaphores;


-- ── Bloco 3.8: Lock manager memory ───────────────────────────────────────
SELECT
    name,
    pages_kb / 1024.0 AS [Lock Memory MB],
    virtual_memory_committed_kb / 1024.0 AS [Committed MB]
FROM sys.dm_os_memory_clerks
WHERE type = 'OBJECTSTORE_LOCK_MANAGER';


-- ── Bloco 3.9: DBCC MEMORYSTATUS (resumo) ─────────────────────────────────
-- Roda como comando, output em múltiplos resultsets — usar SSMS
DBCC MEMORYSTATUS;
