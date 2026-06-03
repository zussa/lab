/*
  Módulo 6 – Index Internals II: Columnstore + In-Memory OLTP (Hekaton)
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: row groups, segments, delta store, batch mode; hash index, schema-only.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 6.1: Criar Nonclustered Columnstore em tabela grande ───────────
-- Sales.OrderLines é a maior tabela do WWI, candidato natural
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'NCCI_OrderLines_Demo' AND object_id = OBJECT_ID('Sales.OrderLines'))
    DROP INDEX NCCI_OrderLines_Demo ON Sales.OrderLines;
GO

CREATE NONCLUSTERED COLUMNSTORE INDEX NCCI_OrderLines_Demo
ON Sales.OrderLines (
    OrderID,
    StockItemID,
    Quantity,
    UnitPrice,
    TaxRate,
    LastEditedWhen
);
GO


-- ── Bloco 6.2: Comparar plano — antes/depois (rowstore vs columnstore) ───
-- Inspecione o plano (Ctrl+M para incluir actual plan no SSMS)
SET STATISTICS IO, TIME ON;

-- Versão rowstore (hint força ignorar NCCI)
SELECT
    StockItemID,
    SUM(Quantity * UnitPrice) AS TotalLinhas
FROM Sales.OrderLines WITH (INDEX(PK_Sales_OrderLines))
GROUP BY StockItemID;

-- Versão columnstore (default escolhe NCCI)
SELECT
    StockItemID,
    SUM(Quantity * UnitPrice) AS TotalLinhas
FROM Sales.OrderLines
GROUP BY StockItemID;

SET STATISTICS IO, TIME OFF;
GO


-- ── Bloco 6.3: Inspecionar row groups ─────────────────────────────────────
SELECT
    OBJECT_NAME(rg.object_id)                      AS [Tabela],
    i.name                                         AS [Index],
    rg.partition_number,
    rg.row_group_id,
    rg.state_desc,                                 -- COMPRESSED / OPEN / CLOSED / TOMBSTONE
    rg.total_rows,
    rg.deleted_rows,
    rg.size_in_bytes / 1024.0 / 1024               AS [Size MB],
    CAST(100.0 * rg.deleted_rows / NULLIF(rg.total_rows, 0) AS DECIMAL(5,2)) AS [% Deletado]
FROM sys.column_store_row_groups rg
JOIN sys.indexes i ON i.object_id = rg.object_id AND i.index_id = rg.index_id
ORDER BY rg.total_rows DESC;


-- ── Bloco 6.4: Row groups subótimos (alvo de REORGANIZE) ─────────────────
-- Critério: COMPRESSED com < 100k linhas → ineficiente
-- ou OPEN/CLOSED há tempo (tuple mover não rodou)
SELECT
    OBJECT_NAME(rg.object_id)                      AS [Tabela],
    rg.state_desc,
    COUNT(*)                                       AS [Row Groups],
    SUM(rg.total_rows)                             AS [Total Rows],
    AVG(rg.total_rows)                             AS [Avg Rows/RG]
FROM sys.column_store_row_groups rg
WHERE (rg.state_desc = 'COMPRESSED' AND rg.total_rows < 100000)
   OR rg.state_desc IN ('OPEN','CLOSED')
GROUP BY rg.object_id, rg.state_desc;


-- ── Bloco 6.5: Segments por coluna ───────────────────────────────────────
SELECT TOP 30
    OBJECT_NAME(p.object_id)                       AS [Tabela],
    c.name                                         AS [Coluna],
    seg.segment_id,
    seg.row_count,
    seg.encoding_type,                             -- 1=Dictionary, 2=Bit-packing, 3=RLE, 4=Hybrid
    seg.min_data_id,
    seg.max_data_id,
    seg.on_disk_size / 1024.0                      AS [On-disk KB]
FROM sys.column_store_segments seg
JOIN sys.partitions p           ON p.partition_id = seg.partition_id
JOIN sys.columns    c           ON c.object_id = p.object_id AND c.column_id = seg.column_id
WHERE p.object_id = OBJECT_ID('Sales.OrderLines')
ORDER BY seg.segment_id, c.column_id;


-- ── Bloco 6.6: Limpeza demo columnstore ──────────────────────────────────
DROP INDEX NCCI_OrderLines_Demo ON Sales.OrderLines;
GO


-- ────────────────────────────────────────────────────────────────────────
--   IN-MEMORY OLTP (HEKATON)
-- ────────────────────────────────────────────────────────────────────────

-- ── Bloco 6.7: Verificar se DB suporta In-Memory ──────────────────────────
-- Precisa de MEMORY_OPTIMIZED_DATA filegroup
SELECT
    name,
    type_desc,
    physical_name
FROM sys.master_files
WHERE database_id = DB_ID()
  AND type_desc = 'FILESTREAM';

-- Verifica filegroups
SELECT name, type_desc, is_default
FROM sys.filegroups
WHERE type_desc = 'MEMORY_OPTIMIZED_DATA_FILEGROUP';


-- ── Bloco 6.8: Criar memory-optimized table (SCHEMA_ONLY = session state) ─
-- ATENÇÃO: WideWorldImporters padrão pode não ter MEMORY_OPTIMIZED filegroup.
-- Se erro 41337, este bloco serve apenas para discussão.

/*
CREATE TABLE dbo.SessionState_Memory (
    SessionID    UNIQUEIDENTIFIER NOT NULL,
    UserID       INT NOT NULL,
    LastActive   DATETIME2 NOT NULL,
    Payload      NVARCHAR(4000),
    INDEX ix_user HASH (UserID) WITH (BUCKET_COUNT = 100000),
    CONSTRAINT pk_SessionState PRIMARY KEY NONCLUSTERED HASH (SessionID) WITH (BUCKET_COUNT = 1000000)
) WITH (MEMORY_OPTIMIZED = ON, DURABILITY = SCHEMA_ONLY);
GO
*/


-- ── Bloco 6.9: Memory consumption de tabelas in-memory ───────────────────
SELECT
    OBJECT_SCHEMA_NAME(object_id) + '.' + OBJECT_NAME(object_id) AS [Tabela],
    memory_allocated_for_table_kb / 1024.0     AS [Table MB],
    memory_used_by_table_kb / 1024.0           AS [Table Used MB],
    memory_allocated_for_indexes_kb / 1024.0   AS [Indexes MB],
    memory_used_by_indexes_kb / 1024.0         AS [Indexes Used MB]
FROM sys.dm_db_xtp_table_memory_stats
ORDER BY memory_allocated_for_table_kb DESC;


-- ── Bloco 6.10: XTP checkpoint files (Hekaton durability) ────────────────
SELECT
    container_id,
    container_guid,
    file_type_desc,
    state_desc,
    file_size_in_bytes / 1024.0 / 1024 AS [Size MB],
    inserted_row_count,
    deleted_row_count
FROM sys.dm_db_xtp_checkpoint_files
WHERE state_desc NOT IN ('PRECREATED','MERGE TARGET');
