/*
  Módulo 5 – Index Internals I: Heaps e B-tree
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: fragmentação, page splits, REBUILD vs REORGANIZE.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 5.1: Visão geral dos índices de uma tabela ──────────────────────
SELECT
    i.index_id,
    i.name                                  AS [Index Name],
    i.type_desc,                            -- HEAP / CLUSTERED / NONCLUSTERED / CLUSTERED COLUMNSTORE / etc.
    i.is_unique,
    i.is_primary_key,
    i.is_unique_constraint,
    i.fill_factor,
    i.has_filter,
    i.filter_definition,
    ps.row_count
FROM sys.indexes i
JOIN sys.dm_db_partition_stats ps
    ON ps.object_id = i.object_id AND ps.index_id = i.index_id
WHERE i.object_id = OBJECT_ID('Sales.OrderLines')
ORDER BY i.index_id;


-- ── Bloco 5.2: Composição das chaves de cada índice ──────────────────────
SELECT
    i.name                                  AS [Index],
    ic.key_ordinal,
    c.name                                  AS [Coluna],
    ic.is_included_column                   AS [INCLUDED?],
    ic.is_descending_key,
    t.name                                  AS [Tipo],
    c.max_length,
    c.precision,
    c.scale
FROM sys.indexes i
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns c         ON c.object_id = ic.object_id AND c.column_id = ic.column_id
JOIN sys.types t           ON t.user_type_id = c.user_type_id
WHERE i.object_id = OBJECT_ID('Sales.OrderLines')
ORDER BY i.index_id, ic.is_included_column, ic.key_ordinal;


-- ── Bloco 5.3: Fragmentação (LIMITED — leve, OK em produção) ─────────────
SELECT
    OBJECT_NAME(ips.object_id)              AS [Tabela],
    i.name                                  AS [Index],
    ips.index_type_desc,
    ips.page_count,
    ips.avg_fragmentation_in_percent,
    ips.avg_page_space_used_in_percent,
    CASE
        WHEN ips.avg_fragmentation_in_percent < 5  THEN 'OK'
        WHEN ips.avg_fragmentation_in_percent < 30 THEN 'REORGANIZE'
        ELSE                                            'REBUILD'
    END                                     AS [Sugestão]
FROM sys.dm_db_index_physical_stats(
    DB_ID('WideWorldImporters'),
    NULL,
    NULL,
    NULL,
    'LIMITED'
) ips
JOIN sys.indexes i ON i.object_id = ips.object_id AND i.index_id = ips.index_id
WHERE ips.page_count > 100                          -- ignora índices pequenos
  AND ips.index_type_desc IN ('CLUSTERED INDEX','NONCLUSTERED INDEX')
ORDER BY ips.avg_fragmentation_in_percent DESC;


-- ── Bloco 5.4: Operational stats — page splits, lookups, locks ───────────
SELECT TOP 20
    OBJECT_NAME(ios.object_id)              AS [Tabela],
    i.name                                  AS [Index],
    ios.leaf_insert_count,
    ios.leaf_update_count,
    ios.leaf_delete_count,
    ios.leaf_allocation_count               AS [Page Splits (alloc)],
    ios.leaf_page_merge_count               AS [Page Merges],
    ios.range_scan_count,
    ios.singleton_lookup_count,
    ios.row_lock_count,
    ios.row_lock_wait_count,
    ios.page_lock_count,
    ios.page_lock_wait_count,
    ios.lock_escalation_attempt_count,
    ios.lock_escalation_count
FROM sys.dm_db_index_operational_stats(DB_ID('WideWorldImporters'), NULL, NULL, NULL) ios
JOIN sys.indexes i ON i.object_id = ios.object_id AND i.index_id = ios.index_id
WHERE ios.leaf_allocation_count > 0
ORDER BY ios.leaf_allocation_count DESC;


-- ── Bloco 5.5: Demo controlado — induzir page splits ─────────────────────
-- Cria tabela com VARCHAR que cresce em UPDATE → page splits bad
CREATE TABLE dbo.PageSplitDemo (
    id      INT IDENTITY PRIMARY KEY,
    payload VARCHAR(2000)
);
GO

-- Insere 5000 linhas com payload pequeno
INSERT INTO dbo.PageSplitDemo (payload)
SELECT REPLICATE('A', 50)
FROM sys.all_objects a CROSS JOIN sys.all_objects b
WHERE 0 = (SELECT COUNT(*) FROM dbo.PageSplitDemo);
-- ajuste se inseriu demais
DELETE FROM dbo.PageSplitDemo WHERE id > 5000;
GO

-- Snapshot ANTES de updates
SELECT leaf_allocation_count, leaf_update_count
FROM sys.dm_db_index_operational_stats(DB_ID(), OBJECT_ID('dbo.PageSplitDemo'), NULL, NULL);
GO

-- UPDATE que faz cada linha crescer 50 → 1800 caracteres (força splits)
UPDATE dbo.PageSplitDemo
SET payload = REPLICATE('X', 1800)
WHERE id % 2 = 0;
GO

-- Snapshot DEPOIS
SELECT leaf_allocation_count, leaf_update_count
FROM sys.dm_db_index_operational_stats(DB_ID(), OBJECT_ID('dbo.PageSplitDemo'), NULL, NULL);
GO

-- Cleanup
DROP TABLE dbo.PageSplitDemo;
GO


-- ── Bloco 5.6: REBUILD vs REORGANIZE — demonstração de log gerado ────────
-- ATENÇÃO: roda contra Sales.OrderLines, mas em modo OFFLINE só por dev — não rode em prod
USE WideWorldImporters;
GO

CHECKPOINT;
GO

-- Volume de log antes
DECLARE @logBefore BIGINT = (SELECT SUM(used_log_space_in_bytes) FROM sys.dm_db_log_space_usage);

-- REBUILD ONLINE (simulação — ATENÇÃO em produção)
-- ALTER INDEX PK_Sales_OrderLines ON Sales.OrderLines REBUILD WITH (ONLINE = ON);

-- REORGANIZE (sempre online, sempre seguro)
ALTER INDEX PK_Sales_OrderLines ON Sales.OrderLines REORGANIZE;
GO

DECLARE @logAfter BIGINT = (SELECT SUM(used_log_space_in_bytes) FROM sys.dm_db_log_space_usage);
SELECT (@logAfter - @logBefore) / 1024.0 / 1024 AS [Log gerado MB];
