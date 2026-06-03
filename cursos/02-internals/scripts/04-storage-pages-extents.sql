/*
  Módulo 4 – Storage Internals: Páginas, Extents, Allocation Maps
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: estrutura física de páginas, allocation maps, tempdb contention.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 4.1: Páginas alocadas para uma tabela conhecida ─────────────────
-- DMV não documentada mas comumente usada
SELECT TOP 20
    allocated_page_file_id,
    allocated_page_page_id,
    page_type_desc,
    allocation_unit_type_desc,
    is_iam_page,
    is_mixed_page_allocation,
    page_level,
    has_ghost_records
FROM sys.dm_db_database_page_allocations(
    DB_ID('WideWorldImporters'),
    OBJECT_ID('Sales.Orders'),
    1,         -- index_id (1 = clustered)
    NULL,
    'DETAILED'
)
WHERE page_type_desc IS NOT NULL
ORDER BY allocated_page_file_id, allocated_page_page_id;


-- ── Bloco 4.2: Inspecionar fisicamente UMA página específica ─────────────
-- Pegue um page_id do bloco anterior e substitua abaixo
DBCC TRACEON(3604);     -- habilita output do DBCC PAGE
GO

-- Sintaxe: DBCC PAGE (database, file_id, page_id, print_option)
-- print_option: 0 (header only), 1 (header+linhas), 2 (header+bytes), 3 (header+linhas detalhadas)
-- AJUSTE o page_id abaixo com base no bloco 4.1:
DBCC PAGE ('WideWorldImporters', 1, 1392, 1);
GO


-- ── Bloco 4.3: Allocation units por objeto ────────────────────────────────
SELECT TOP 30
    OBJECT_NAME(p.object_id)                          AS [Tabela],
    i.name                                            AS [Index],
    p.partition_number,
    au.type_desc                                      AS [Allocation Unit],
    au.total_pages,
    au.used_pages,
    au.data_pages,
    au.total_pages * 8 / 1024.0                       AS [Total MB]
FROM sys.partitions p
JOIN sys.indexes    i  ON i.object_id = p.object_id AND i.index_id = p.index_id
JOIN sys.allocation_units au ON au.container_id = p.partition_id
WHERE p.object_id > 100
ORDER BY au.total_pages DESC;


-- ── Bloco 4.4: Tempdb file metrics ────────────────────────────────────────
SELECT
    mf.file_id,
    mf.name                                           AS [Logical Name],
    mf.physical_name                                  AS [Path],
    mf.size * 8 / 1024.0                              AS [Size MB],
    vfs.num_of_reads,
    vfs.num_of_writes,
    vfs.io_stall_read_ms,
    vfs.io_stall_write_ms,
    CASE WHEN vfs.num_of_reads = 0 THEN 0
         ELSE vfs.io_stall_read_ms / vfs.num_of_reads END   AS [Avg Read ms],
    CASE WHEN vfs.num_of_writes = 0 THEN 0
         ELSE vfs.io_stall_write_ms / vfs.num_of_writes END AS [Avg Write ms]
FROM tempdb.sys.master_files mf
CROSS APPLY sys.dm_io_virtual_file_stats(2, mf.file_id) vfs
WHERE mf.type_desc = 'ROWS'
ORDER BY mf.file_id;


-- ── Bloco 4.5: PAGELATCH contention em tempdb (PFS/GAM/SGAM) ──────────────
-- 2:1:1 = file 2 (tempdb), page 1 = PFS
-- 2:1:2 = GAM ; 2:1:3 = SGAM
-- Padrão: 2:1:N onde N = (1 + PFS_INTERVAL * k) → outras PFS pages em files maiores
SELECT
    wait_type,
    waiting_tasks_count,
    wait_time_ms,
    max_wait_time_ms,
    signal_wait_time_ms
FROM sys.dm_os_wait_stats
WHERE wait_type IN ('PAGELATCH_UP','PAGELATCH_EX','PAGELATCH_SH',
                    'PAGEIOLATCH_SH','PAGEIOLATCH_EX','PAGEIOLATCH_UP')
  AND waiting_tasks_count > 0
ORDER BY wait_time_ms DESC;


-- ── Bloco 4.6: Snapshot ativo — tasks esperando em PAGELATCH ────────────
SELECT
    wt.session_id,
    wt.wait_type,
    wt.wait_duration_ms,
    wt.resource_description,           -- pageid em formato file:page
    wt.blocking_session_id,
    s.host_name,
    s.program_name,
    DB_NAME(r.database_id)             AS [DB]
FROM sys.dm_os_waiting_tasks wt
LEFT JOIN sys.dm_exec_sessions s ON s.session_id = wt.session_id
LEFT JOIN sys.dm_exec_requests r ON r.session_id = wt.session_id
WHERE wt.wait_type LIKE 'PAGELATCH%'
   OR wt.wait_type LIKE 'PAGEIOLATCH%'
ORDER BY wt.wait_duration_ms DESC;


-- ── Bloco 4.7: Tempdb data files vs schedulers (precisa estar igual) ─────
-- Boa prática: 1 data file por scheduler (até 8). Mais que isso, retornos marginais.
SELECT
    (SELECT COUNT(*) FROM tempdb.sys.database_files WHERE type_desc = 'ROWS') AS [tempdb data files],
    (SELECT COUNT(*) FROM sys.dm_os_schedulers
     WHERE status = 'VISIBLE ONLINE' AND scheduler_id < 1048576)              AS [Visible schedulers],
    CASE
        WHEN (SELECT COUNT(*) FROM tempdb.sys.database_files WHERE type_desc = 'ROWS') <
             (SELECT COUNT(*) FROM sys.dm_os_schedulers WHERE status = 'VISIBLE ONLINE' AND scheduler_id < 1048576)
        THEN 'Considere adicionar tempdb files'
        ELSE 'OK ou excesso'
    END                                                                       AS [Diagnóstico];


-- ── Bloco 4.8: Forwarded records em heaps ─────────────────────────────────
-- Heaps com forwarded records dobram I/O em scans
SELECT
    OBJECT_NAME(ips.object_id, ips.database_id)       AS [Tabela],
    ips.index_type_desc,
    ips.page_count,
    ips.forwarded_record_count,
    CAST(100.0 * ips.forwarded_record_count / NULLIF(ips.record_count, 0) AS DECIMAL(5,2))
                                                      AS [% Forwarded]
FROM sys.dm_db_index_physical_stats(
    DB_ID('WideWorldImporters'),
    NULL,    -- todas as tabelas
    NULL,
    NULL,
    'DETAILED'
) ips
WHERE ips.index_type_desc = 'HEAP'
  AND ips.forwarded_record_count > 0
ORDER BY ips.forwarded_record_count DESC;
