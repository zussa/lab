/*
  Módulo 8 – Locking e Latching
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: blocking chains, deadlock graph, latches, lock escalation.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 8.1: Locks ativos no momento ────────────────────────────────────
SELECT TOP 50
    request_session_id                   AS [SPID],
    resource_database_id                 AS [DB ID],
    DB_NAME(resource_database_id)        AS [DB],
    resource_type,                       -- DATABASE / OBJECT / PAGE / KEY / RID / etc.
    resource_description,
    request_mode,                        -- S, X, U, IS, IX, SIX, Sch-S, Sch-M
    request_type,
    request_status,                      -- GRANT / WAIT / CONVERT
    request_owner_type
FROM sys.dm_tran_locks
WHERE request_session_id > 50            -- ignora system sessions
ORDER BY request_session_id;


-- ── Bloco 8.2: Blocking chain (recursive CTE) ────────────────────────────
WITH BlockingTree AS (
    -- Anchor: sessões SEM blocker (cabeça da chain)
    SELECT
        r.session_id,
        r.blocking_session_id,
        0           AS level,
        CAST(r.session_id AS VARCHAR(MAX)) AS chain
    FROM sys.dm_exec_requests r
    WHERE r.blocking_session_id = 0
      AND EXISTS (SELECT 1 FROM sys.dm_exec_requests r2
                  WHERE r2.blocking_session_id = r.session_id)

    UNION ALL

    -- Recursive: quem está esperando
    SELECT
        r.session_id,
        r.blocking_session_id,
        bt.level + 1,
        bt.chain + ' -> ' + CAST(r.session_id AS VARCHAR(20))
    FROM sys.dm_exec_requests r
    JOIN BlockingTree bt ON bt.session_id = r.blocking_session_id
)
SELECT
    bt.level,
    bt.session_id,
    bt.blocking_session_id,
    bt.chain,
    r.wait_type,
    r.wait_time,
    r.wait_resource,
    DB_NAME(r.database_id) AS [DB],
    LEFT(qt.text, 150)     AS [SQL]
FROM BlockingTree bt
LEFT JOIN sys.dm_exec_requests r ON r.session_id = bt.session_id
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) qt
ORDER BY bt.level, bt.session_id;


-- ── Bloco 8.3: Sessões esperando recursos (waiting_tasks) ────────────────
SELECT
    wt.session_id,
    wt.wait_duration_ms,
    wt.wait_type,
    wt.resource_description,
    wt.blocking_session_id,
    wt.resource_address,
    s.host_name,
    s.program_name,
    DB_NAME(r.database_id) AS [DB],
    LEFT(qt.text, 150)     AS [SQL]
FROM sys.dm_os_waiting_tasks wt
LEFT JOIN sys.dm_exec_sessions s ON s.session_id = wt.session_id
LEFT JOIN sys.dm_exec_requests r ON r.session_id = wt.session_id
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) qt
WHERE wt.session_id > 50
ORDER BY wt.wait_duration_ms DESC;


-- ── Bloco 8.4: Top latches do servidor ───────────────────────────────────
SELECT TOP 20
    latch_class,
    waiting_requests_count,
    wait_time_ms,
    max_wait_time_ms,
    wait_time_ms / NULLIF(waiting_requests_count, 0) AS [Avg Wait ms]
FROM sys.dm_os_latch_stats
WHERE waiting_requests_count > 0
ORDER BY wait_time_ms DESC;


-- ── Bloco 8.5: Spinlocks (apenas curiosidade — raramente relevante) ──────
SELECT TOP 20
    name,
    collisions,
    spins,
    spins_per_collision,
    sleep_time,
    backoffs,
    CAST(100.0 * collisions / NULLIF(spins, 0) AS DECIMAL(10,6)) AS [% Collisions]
FROM sys.dm_os_spinlock_stats
WHERE collisions > 0
ORDER BY spins DESC;


-- ── Bloco 8.6: Lock escalation history (operational stats) ───────────────
SELECT
    OBJECT_NAME(ios.object_id) AS [Tabela],
    i.name                     AS [Index],
    ios.lock_escalation_attempt_count,
    ios.lock_escalation_count,
    ios.row_lock_count,
    ios.page_lock_count,
    ios.row_lock_wait_count,
    ios.page_lock_wait_count
FROM sys.dm_db_index_operational_stats(DB_ID('WideWorldImporters'), NULL, NULL, NULL) ios
JOIN sys.indexes i ON i.object_id = ios.object_id AND i.index_id = ios.index_id
WHERE ios.lock_escalation_count > 0
ORDER BY ios.lock_escalation_count DESC;


-- ── Bloco 8.7: Deadlock graph reader (system_health xevent) ──────────────
WITH SystemHealth AS (
    SELECT CAST(event_data AS XML) AS event_xml
    FROM (
        SELECT CAST(target_data AS XML) AS target_xml
        FROM sys.dm_xe_session_targets st
        JOIN sys.dm_xe_sessions s ON s.address = st.event_session_address
        WHERE s.name = 'system_health'
          AND st.target_name = 'ring_buffer'
    ) AS t
    CROSS APPLY target_xml.nodes('//RingBufferTarget/event[@name="xml_deadlock_report"]') AS x(event_data)
)
SELECT
    event_xml.value('(event/@timestamp)[1]', 'datetime2') AS [Deadlock Time],
    event_xml.value('(event/data[@name="xml_report"]/value/deadlock/victim-list/victimProcess/@id)[1]', 'NVARCHAR(50)')
        AS [Victim Process],
    event_xml.query('event/data[@name="xml_report"]/value/deadlock') AS [Deadlock Graph]
FROM SystemHealth
ORDER BY event_xml.value('(event/@timestamp)[1]', 'datetime2') DESC;


-- ── Bloco 8.8: Demo controlado de blocking ───────────────────────────────
/*
   Execute em DUAS sessões diferentes do SSMS:

   Sessão A:
       USE WideWorldImporters;
       BEGIN TRAN;
       UPDATE Sales.Customers
       SET DeliveryRun = 'BLOCK-TEST'
       WHERE CustomerID = 1;
       -- (não comite, deixe aberta)

   Sessão B:
       USE WideWorldImporters;
       SELECT CustomerID, DeliveryRun
       FROM Sales.Customers
       WHERE CustomerID = 1;
       -- (vai ficar bloqueada)

   Em uma 3a sessão, rode os blocos 8.2 e 8.3 — verá a chain.

   Para limpar: ROLLBACK na Sessão A.
*/


-- ── Bloco 8.9: Lock waits summary (visão consolidada) ───────────────────
SELECT
    wait_type,
    waiting_tasks_count,
    wait_time_ms,
    wait_time_ms - signal_wait_time_ms AS resource_wait_ms,
    signal_wait_time_ms
FROM sys.dm_os_wait_stats
WHERE wait_type LIKE 'LCK_M_%'
  AND waiting_tasks_count > 0
ORDER BY wait_time_ms DESC;
