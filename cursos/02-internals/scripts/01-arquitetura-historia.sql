/*
  Módulo 1 – História e Arquitetura Geral
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025
  Banco: WideWorldImporters

  Execute bloco por bloco (F5 no bloco selecionado no SSMS).
*/
USE [WideWorldImporters];
GO

-- ── Bloco 1.1: Identificação da instância (build, edição, OS) ─────────────
SELECT
    @@SERVERNAME                                          AS [Servidor],
    SERVERPROPERTY('ProductVersion')                      AS [Build],
    SERVERPROPERTY('ProductLevel')                        AS [SP/RTM/CU],
    SERVERPROPERTY('Edition')                             AS [Edição],
    SERVERPROPERTY('EngineEdition')                       AS [EngineEdition], -- 3=Enterprise, 4=Express, 5=Azure SQL DB, 6=Synapse, 8=Azure SQL MI
    SERVERPROPERTY('IsHadrEnabled')                       AS [AG Habilitado],
    SERVERPROPERTY('IsClustered')                         AS [FCI],
    SERVERPROPERTY('Collation')                           AS [Collation Servidor],
    SERVERPROPERTY('LCID')                                AS [LCID],
    SERVERPROPERTY('MachineName')                         AS [Máquina],
    SERVERPROPERTY('InstanceName')                        AS [Instância],
    CONVERT(VARCHAR(20), SERVERPROPERTY('LicenseType'))   AS [License];


-- ── Bloco 1.2: @@VERSION decodificado ─────────────────────────────────────
SELECT @@VERSION AS [Versão Completa];
-- Inspecione: produto + versão + edição + OS + arquitetura


-- ── Bloco 1.3: Info do sistema (CPUs, NUMA, memória) ──────────────────────
SELECT
    cpu_count                                AS [CPUs lógicas],
    hyperthread_ratio                        AS [Threads por core físico],
    cpu_count / hyperthread_ratio            AS [Cores físicos estimados],
    physical_memory_kb / 1024 / 1024         AS [RAM física GB],
    virtual_memory_kb / 1024 / 1024          AS [Virtual GB],
    committed_kb / 1024 / 1024               AS [SQL Committed GB],
    committed_target_kb / 1024 / 1024        AS [SQL Target GB],
    sqlserver_start_time                     AS [Uptime desde],
    DATEDIFF(HOUR, sqlserver_start_time, SYSDATETIME()) AS [Uptime horas]
FROM sys.dm_os_sys_info;


-- ── Bloco 1.4: Bancos da instância + recovery model ───────────────────────
SELECT
    database_id,
    name                       AS [Database],
    state_desc                 AS [Estado],
    recovery_model_desc        AS [Recovery Model],
    compatibility_level        AS [CompatLevel],
    is_read_committed_snapshot_on AS [RCSI],
    snapshot_isolation_state_desc AS [Snapshot],
    is_auto_close_on,
    is_auto_shrink_on,
    log_reuse_wait_desc        AS [Log Reuse Wait],
    create_date
FROM sys.databases
ORDER BY database_id;


-- ── Bloco 1.5: Configurações da instância (sp_configure equivalente) ─────
SELECT
    name                                AS [Setting],
    value                               AS [Configured],
    value_in_use                        AS [Running],
    minimum                             AS [Min],
    maximum                             AS [Max],
    is_dynamic                          AS [Dinâmico],
    is_advanced                         AS [Avançado],
    description
FROM sys.configurations
WHERE value <> value_in_use   -- só os que precisam de RECONFIGURE
   OR name IN (
       'max degree of parallelism',
       'cost threshold for parallelism',
       'max server memory (MB)',
       'min server memory (MB)',
       'optimize for ad hoc workloads',
       'remote query timeout (s)',
       'backup compression default'
   )
ORDER BY name;


-- ── Bloco 1.6: Espaço por database e arquivos ─────────────────────────────
SELECT
    DB_NAME(database_id)                      AS [Database],
    type_desc                                 AS [Tipo Arquivo],
    name                                      AS [Logical Name],
    physical_name                             AS [Path],
    size * 8 / 1024                           AS [Size MB],
    CASE WHEN max_size = -1 THEN -1 ELSE max_size * 8 / 1024 END AS [Max MB],
    growth                                    AS [Growth Raw],
    is_percent_growth                         AS [% Growth]
FROM sys.master_files
WHERE database_id > 4   -- exclui system DBs
ORDER BY database_id, type;


-- ── Bloco 1.7: Tamanho real do WideWorldImporters por schema ──────────────
USE [WideWorldImporters];
GO

SELECT
    s.name                                          AS [Schema],
    t.name                                          AS [Tabela],
    SUM(p.rows)                                     AS [Linhas Aprox],
    SUM(a.total_pages) * 8 / 1024.0                 AS [Tamanho MB],
    SUM(a.used_pages) * 8 / 1024.0                  AS [Used MB],
    SUM(a.data_pages) * 8 / 1024.0                  AS [Data MB]
FROM sys.tables          t
JOIN sys.schemas         s ON s.schema_id = t.schema_id
JOIN sys.partitions      p ON p.object_id = t.object_id AND p.index_id <= 1
JOIN sys.allocation_units a ON a.container_id = p.partition_id
GROUP BY s.name, t.name
ORDER BY SUM(a.total_pages) DESC;


-- ── Bloco 1.8: Camadas do motor (DLLs carregadas) ─────────────────────────
SELECT
    name,
    description,
    company,
    file_version,
    base_address
FROM sys.dm_os_loaded_modules
WHERE name LIKE '%sqlmin%'      -- engine principal
   OR name LIKE '%sqlservr%'
   OR name LIKE '%sqllang%'
   OR name LIKE '%xtp%'         -- in-memory OLTP
   OR name LIKE '%xevent%'      -- extended events
ORDER BY name;
