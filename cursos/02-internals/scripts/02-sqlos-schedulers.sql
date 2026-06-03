/*
  Módulo 2 – SQLOS: Schedulers, Workers, NUMA
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: diagnóstico de CPU pressure via signal_wait + estrutura SQLOS.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 2.1: Schedulers visíveis (1 por CPU lógica) ─────────────────────
SELECT
    scheduler_id,
    cpu_id,
    parent_node_id                       AS [NUMA Node],
    status,                              -- VISIBLE ONLINE / HIDDEN ONLINE / VISIBLE OFFLINE
    is_online,
    current_tasks_count                  AS [Tasks total],
    runnable_tasks_count                 AS [Runnable Queue],
    current_workers_count                AS [Workers ativos],
    active_workers_count                 AS [Workers running],
    work_queue_count                     AS [Tasks na fila],
    pending_disk_io_count                AS [I/Os pendentes],
    load_factor                          AS [Load]
FROM sys.dm_os_schedulers
WHERE scheduler_id < 1048576             -- só schedulers de usuário (não internos)
ORDER BY parent_node_id, scheduler_id;


-- ── Bloco 2.2: NUMA Nodes ─────────────────────────────────────────────────
SELECT
    node_id,
    node_state_desc                      AS [Estado],
    memory_node_id,
    cpu_affinity_mask,
    online_scheduler_count,
    idle_scheduler_count,
    active_worker_count,
    avg_load_balance,
    resource_monitor_state
FROM sys.dm_os_nodes
WHERE node_state_desc <> 'ONLINE DAC'
ORDER BY node_id;


-- ── Bloco 2.3: Workers e seus estados ─────────────────────────────────────
SELECT
    state,                               -- RUNNING / RUNNABLE / SUSPENDED
    COUNT(*)                             AS [Quantidade]
FROM sys.dm_os_workers
GROUP BY state
ORDER BY COUNT(*) DESC;


-- ── Bloco 2.4: Tasks em execução com worker correspondente ───────────────
SELECT TOP 50
    t.task_address,
    t.task_state,
    t.scheduler_id,
    s.parent_node_id                     AS [NUMA],
    w.worker_address,
    w.state                              AS [Worker State],
    w.last_wait_type                     AS [Último Wait],
    t.session_id,
    DB_NAME(r.database_id)               AS [Database],
    LEFT(qt.text, 80)                    AS [SQL (parcial)]
FROM sys.dm_os_tasks t
LEFT JOIN sys.dm_os_workers w ON w.worker_address = t.worker_address
LEFT JOIN sys.dm_os_schedulers s ON s.scheduler_id = t.scheduler_id
LEFT JOIN sys.dm_exec_requests r ON r.session_id = t.session_id
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) qt
WHERE t.session_id IS NOT NULL
ORDER BY t.scheduler_id;


-- ── Bloco 2.5: Wait stats com signal_wait_time (CPU pressure) ────────────
-- Regra: signal_wait_time_ms / wait_time_ms > 25% sustentado = CPU pressure
WITH WaitTotals AS (
    SELECT
        SUM(wait_time_ms)         AS total_wait_ms,
        SUM(signal_wait_time_ms)  AS total_signal_ms
    FROM sys.dm_os_wait_stats
    WHERE wait_type NOT IN (
        'BROKER_TASK_STOP','CHECKPOINT_QUEUE','CLR_AUTO_EVENT','CLR_MANUAL_EVENT',
        'CLR_SEMAPHORE','DBMIRROR_DBM_EVENT','DBMIRROR_EVENTS_QUEUE','DBMIRRORING_CMD',
        'DIRTY_PAGE_POLL','DISPATCHER_QUEUE_SEMAPHORE','FT_IFTS_SCHEDULER_IDLE_WAIT',
        'FT_IFTSHC_MUTEX','HADR_FILESTREAM_IOMGR_IOCOMPLETION','HADR_LOGCAPTURE_WAIT',
        'HADR_TIMER_TASK','HADR_WORK_QUEUE','KSOURCE_WAKEUP','LAZYWRITER_SLEEP',
        'LOGMGR_QUEUE','MEMORY_ALLOCATION_EXT','ONDEMAND_TASK_QUEUE','PARALLEL_REDO_WORKER_WAIT_WORK',
        'PREEMPTIVE_HADR_LEASE_MECHANISM','PREEMPTIVE_SP_SERVER_DIAGNOSTICS','PREEMPTIVE_OS_LIBRARYOPS',
        'PREEMPTIVE_OS_COMOPS','PREEMPTIVE_OS_CRYPTOPS','PREEMPTIVE_OS_PIPEOPS',
        'PREEMPTIVE_OS_AUTHENTICATIONOPS','PREEMPTIVE_OS_GENERICOPS','PREEMPTIVE_OS_VERIFYTRUST',
        'PREEMPTIVE_OS_FILEOPS','PREEMPTIVE_OS_DEVICEOPS','PREEMPTIVE_OS_QUERYREGISTRY',
        'PREEMPTIVE_OS_WRITEFILE','PREEMPTIVE_XE_GETTARGETSTATE','PWAIT_ALL_COMPONENTS_INITIALIZED',
        'PWAIT_DIRECTLOGCONSUMER_GETNEXT','QDS_PERSIST_TASK_MAIN_LOOP_SLEEP','QDS_ASYNC_QUEUE',
        'QDS_CLEANUP_STALE_QUERIES_TASK_MAIN_LOOP_SLEEP','REQUEST_FOR_DEADLOCK_SEARCH',
        'RESOURCE_QUEUE','SERVER_IDLE_CHECK','SLEEP_BPOOL_FLUSH','SLEEP_DBSTARTUP',
        'SLEEP_DCOMSTARTUP','SLEEP_MASTERDBREADY','SLEEP_MASTERMDREADY','SLEEP_MASTERUPGRADED',
        'SLEEP_MSDBSTARTUP','SLEEP_SYSTEMTASK','SLEEP_TASK','SLEEP_TEMPDBSTARTUP',
        'SNI_HTTP_ACCEPT','SP_SERVER_DIAGNOSTICS_SLEEP','SQLTRACE_BUFFER_FLUSH',
        'SQLTRACE_INCREMENTAL_FLUSH_SLEEP','SQLTRACE_WAIT_ENTRIES','WAIT_FOR_RESULTS',
        'WAITFOR','WAITFOR_TASKSHUTDOWN','WAIT_XTP_RECOVERY','WAIT_XTP_HOST_WAIT',
        'WAIT_XTP_OFFLINE_CKPT_NEW_LOG','WAIT_XTP_CKPT_CLOSE','XE_DISPATCHER_JOIN',
        'XE_DISPATCHER_WAIT','XE_TIMER_EVENT'
    )
)
SELECT
    total_wait_ms                                                  AS [Total Wait ms],
    total_signal_ms                                                AS [Total Signal ms],
    CAST(100.0 * total_signal_ms / NULLIF(total_wait_ms, 0) AS DECIMAL(5,2))
                                                                   AS [Signal %],
    CASE
        WHEN 100.0 * total_signal_ms / NULLIF(total_wait_ms, 0) >= 25 THEN 'CPU PRESSURE'
        WHEN 100.0 * total_signal_ms / NULLIF(total_wait_ms, 0) >= 15 THEN 'Atenção'
        ELSE 'OK'
    END                                                            AS [Diagnóstico]
FROM WaitTotals;


-- ── Bloco 2.6: Top 15 waits do servidor (filtrando idle) ──────────────────
WITH Filtered AS (
    SELECT
        wait_type,
        wait_time_ms,
        signal_wait_time_ms,
        waiting_tasks_count,
        wait_time_ms - signal_wait_time_ms AS resource_wait_time_ms,
        100.0 * wait_time_ms / SUM(wait_time_ms) OVER() AS pct
    FROM sys.dm_os_wait_stats
    WHERE wait_type NOT IN (
        'BROKER_TASK_STOP','CHECKPOINT_QUEUE','CLR_AUTO_EVENT','CLR_MANUAL_EVENT',
        'CLR_SEMAPHORE','DBMIRROR_DBM_EVENT','DBMIRROR_EVENTS_QUEUE','DBMIRRORING_CMD',
        'DIRTY_PAGE_POLL','DISPATCHER_QUEUE_SEMAPHORE','FT_IFTS_SCHEDULER_IDLE_WAIT',
        'FT_IFTSHC_MUTEX','HADR_FILESTREAM_IOMGR_IOCOMPLETION','HADR_LOGCAPTURE_WAIT',
        'HADR_TIMER_TASK','HADR_WORK_QUEUE','KSOURCE_WAKEUP','LAZYWRITER_SLEEP',
        'LOGMGR_QUEUE','PARALLEL_REDO_WORKER_WAIT_WORK','REQUEST_FOR_DEADLOCK_SEARCH',
        'RESOURCE_QUEUE','SERVER_IDLE_CHECK','SLEEP_TASK','SQLTRACE_WAIT_ENTRIES',
        'WAITFOR','XE_DISPATCHER_JOIN','XE_DISPATCHER_WAIT','XE_TIMER_EVENT'
    )
      AND waiting_tasks_count > 0
)
SELECT TOP 15
    wait_type,
    waiting_tasks_count,
    wait_time_ms,
    resource_wait_time_ms,
    signal_wait_time_ms,
    CAST(pct AS DECIMAL(5,2)) AS [% do total]
FROM Filtered
ORDER BY wait_time_ms DESC;


-- ── Bloco 2.7: Snapshot — runnable_tasks_count (rodar várias vezes) ──────
-- Se vier valor > 0 sustentado, há contenção de CPU
SELECT
    SUM(runnable_tasks_count) AS [Total Runnable Agora],
    AVG(runnable_tasks_count) AS [Avg por Scheduler],
    MAX(runnable_tasks_count) AS [Max Scheduler]
FROM sys.dm_os_schedulers
WHERE scheduler_id < 1048576;
