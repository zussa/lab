/*
  Módulo 7 – Transaction Log e Recovery
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: VLFs, log_reuse_wait_desc, recovery models, transações fantasma.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 7.1: log_reuse_wait_desc por database ──────────────────────────
SELECT
    name                            AS [Database],
    recovery_model_desc             AS [Recovery Model],
    log_reuse_wait_desc             AS [Por que log não pode ser truncado],
    state_desc,
    is_read_committed_snapshot_on   AS [RCSI],
    snapshot_isolation_state_desc   AS [Snapshot]
FROM sys.databases
ORDER BY name;


-- ── Bloco 7.2: Tamanho do log e espaço usado ─────────────────────────────
SELECT
    database_id,
    DB_NAME(database_id)                      AS [Database],
    total_log_size_in_bytes / 1024.0 / 1024   AS [Log Size MB],
    used_log_space_in_bytes / 1024.0 / 1024   AS [Used MB],
    used_log_space_in_percent                 AS [% Used],
    log_space_in_bytes_since_last_backup / 1024.0 / 1024 AS [Since Backup MB]
FROM sys.dm_db_log_space_usage
ORDER BY used_log_space_in_percent DESC;


-- ── Bloco 7.3: VLFs do database atual ─────────────────────────────────────
-- DMV moderna (2017+) — substitui DBCC LOGINFO
SELECT
    file_id,
    vlf_sequence_number,
    vlf_active                       AS [Ativo],
    vlf_status,                      -- 0 = inactive, 2 = active
    vlf_begin_offset,
    vlf_size_mb,
    vlf_create_lsn
FROM sys.dm_db_log_info(DB_ID('WideWorldImporters'))
ORDER BY vlf_sequence_number;


-- ── Bloco 7.4: Resumo de VLFs por database ───────────────────────────────
-- Boa prática: ≤ 50 VLFs para log < 64 GB
SELECT
    DB_NAME(li.database_id)         AS [Database],
    COUNT(*)                        AS [Total VLFs],
    SUM(CASE WHEN vlf_active = 1 THEN 1 ELSE 0 END) AS [VLFs Ativos],
    AVG(vlf_size_mb)                AS [Tamanho Médio MB],
    MIN(vlf_size_mb)                AS [Min MB],
    MAX(vlf_size_mb)                AS [Max MB],
    CASE
        WHEN COUNT(*) <= 50 THEN 'OK'
        WHEN COUNT(*) <= 200 THEN 'Considere consolidar'
        ELSE 'Fragmentação severa'
    END                             AS [Status]
FROM sys.master_files mf
CROSS APPLY sys.dm_db_log_info(mf.database_id) li
WHERE mf.type_desc = 'LOG'
  AND mf.database_id > 4
GROUP BY li.database_id;


-- ── Bloco 7.5: Identificar transações abertas longas ─────────────────────
DBCC OPENTRAN('WideWorldImporters');
GO


-- ── Bloco 7.6: Sessões com transação ativa (detalhe) ─────────────────────
SELECT
    s.session_id,
    s.login_name,
    s.host_name,
    s.program_name,
    s.last_request_start_time,
    s.last_request_end_time,
    DATEDIFF(SECOND, t.transaction_begin_time, SYSDATETIME()) AS [Tran age sec],
    t.transaction_id,
    t.name                                                    AS [Tran name],
    t.transaction_state,
    LEFT(qt.text, 200)                                        AS [Last SQL]
FROM sys.dm_tran_session_transactions st
JOIN sys.dm_tran_active_transactions  t ON t.transaction_id = st.transaction_id
JOIN sys.dm_exec_sessions             s ON s.session_id = st.session_id
LEFT JOIN sys.dm_exec_connections     c ON c.session_id = s.session_id
OUTER APPLY sys.dm_exec_sql_text(c.most_recent_sql_handle) qt
WHERE t.transaction_state >= 2  -- ativa
ORDER BY t.transaction_begin_time;


-- ── Bloco 7.7: Checkpoint config + diagnóstico ───────────────────────────
-- target_recovery_time_in_seconds = 0 → automatic; > 0 → indirect
SELECT
    name                                AS [Database],
    target_recovery_time_in_seconds     AS [Target Recovery (s)],
    CASE WHEN target_recovery_time_in_seconds = 0
         THEN 'Automatic checkpoint (legacy)'
         ELSE 'Indirect checkpoint'
    END                                 AS [Tipo]
FROM sys.databases
WHERE database_id > 4
ORDER BY name;


-- ── Bloco 7.8: I/O do log file (latência) ────────────────────────────────
-- Latência alta no log = throughput limitado
SELECT
    DB_NAME(vfs.database_id)            AS [Database],
    mf.name                             AS [Logical Name],
    mf.physical_name                    AS [Path],
    vfs.num_of_reads,
    vfs.num_of_writes,
    vfs.io_stall_read_ms / NULLIF(vfs.num_of_reads, 0)   AS [Avg Read ms],
    vfs.io_stall_write_ms / NULLIF(vfs.num_of_writes, 0) AS [Avg Write ms],
    vfs.size_on_disk_bytes / 1024.0 / 1024              AS [Size MB]
FROM sys.dm_io_virtual_file_stats(NULL, NULL) vfs
JOIN sys.master_files mf
    ON mf.database_id = vfs.database_id AND mf.file_id = vfs.file_id
WHERE mf.type_desc = 'LOG'
  AND mf.database_id > 4
ORDER BY (vfs.io_stall_write_ms / NULLIF(vfs.num_of_writes, 0)) DESC;


-- ── Bloco 7.9: Simulação de transação fantasma (para demonstração) ───────
-- Execute na sessão A:
-- BEGIN TRAN;
-- UPDATE Sales.Customers SET DeliveryRun = DeliveryRun WHERE CustomerID = 1;
-- (não COMMIT, deixe aberta)
--
-- Na sessão B, observe:
-- 1) sys.databases.log_reuse_wait_desc = 'ACTIVE_TRANSACTION'
-- 2) DBCC OPENTRAN mostra a sessão A
-- 3) bloco 7.6 mostra detalhes da sessão


-- ── Bloco 7.10: Forçar log truncation (apenas em SIMPLE recovery) ────────
-- CHECKPOINT em SIMPLE recovery model trunca o log imediatamente
-- Em FULL, requer BACKUP LOG.
CHECKPOINT;
GO
