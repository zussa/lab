/*
  Módulo 1 – Explorando o Ambiente
  Banco: WideWorldImporters
  Execute bloco por bloco (F5 no bloco selecionado no SSMS)
*/
USE [WideWorldImporters];
GO

-- ── Bloco 1.1: Informações da instância ───────────────────────────────────
SELECT
    @@SERVERNAME                    AS [Servidor],
    @@VERSION                       AS [Versão],
    SERVERPROPERTY('Edition')       AS [Edição],
    SERVERPROPERTY('ProductLevel')  AS [SP/RTM],
    SERVERPROPERTY('Collation')     AS [Collation];


-- ── Bloco 1.2: Databases da instância ─────────────────────────────────────
SELECT
    name,
    state_desc          AS [Estado],
    recovery_model_desc AS [Recovery Model],
    compatibility_level AS [Compat Level],
    create_date
FROM sys.databases
ORDER BY name;


-- ── Bloco 1.3: Tabelas e linhas do WideWorldImporters ─────────────────────
SELECT
    s.name                          AS [Schema],
    t.name                          AS [Tabela],
    SUM(p.rows)                     AS [Linhas Aprox],
    SUM(a.total_pages) * 8 / 1024   AS [Tamanho MB]
FROM sys.tables      t
JOIN sys.schemas     s ON s.schema_id = t.schema_id
JOIN sys.partitions  p ON p.object_id = t.object_id AND p.index_id <= 1
JOIN sys.allocation_units a ON a.container_id = p.partition_id
GROUP BY s.name, t.name
ORDER BY [Linhas Aprox] DESC;


-- ── Bloco 1.4: Colunas de uma tabela específica ───────────────────────────
SELECT
    COLUMN_NAME,
    DATA_TYPE,
    CHARACTER_MAXIMUM_LENGTH,
    IS_NULLABLE,
    COLUMN_DEFAULT
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'Sales'
  AND TABLE_NAME   = 'Orders'
ORDER BY ORDINAL_POSITION;


-- ── Bloco 1.5: Chaves estrangeiras de Sales.Orders ────────────────────────
SELECT
    fk.name                                     AS [FK],
    OBJECT_NAME(fk.parent_object_id)            AS [Tabela Filha],
    COL_NAME(fkc.parent_object_id, fkc.parent_column_id) AS [Coluna],
    OBJECT_NAME(fk.referenced_object_id)        AS [Tabela Pai],
    COL_NAME(fkc.referenced_object_id, fkc.referenced_column_id) AS [Coluna Ref]
FROM sys.foreign_keys        fk
JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
WHERE fk.parent_object_id = OBJECT_ID('Sales.Orders')
ORDER BY fk.name;


-- ── Bloco 1.6: Índices de Sales.Orders ────────────────────────────────────
SELECT
    i.name          AS [Índice],
    i.type_desc     AS [Tipo],
    STRING_AGG(c.name, ', ') WITHIN GROUP (ORDER BY ic.key_ordinal) AS [Colunas]
FROM sys.indexes       i
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 0
JOIN sys.columns       c  ON c.object_id  = i.object_id AND c.column_id = ic.column_id
WHERE i.object_id = OBJECT_ID('Sales.Orders')
GROUP BY i.name, i.type_desc
ORDER BY i.type_desc, i.name;
