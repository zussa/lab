/*
  01-wait-stats.sql
  ─────────────────────────────────────────────────────────────────────────────
  Top wait types acumulados desde o último restart do SQL Server.
  Filtra waits de idle/background que não indicam pressão real.

  Referência: Paul Randal – https://www.sqlskills.com/blogs/paul/wait-statistics/
  ─────────────────────────────────────────────────────────────────────────────
*/

-- ── 1. Waits acumulados (excluindo benignos) ────────────────────────────────
WITH Waits AS (
    SELECT
        wait_type,
        wait_time_ms / 1000.0                          AS wait_s,
        (wait_time_ms - signal_wait_time_ms) / 1000.0  AS resource_s,
        signal_wait_time_ms / 1000.0                   AS signal_s,
        waiting_tasks_count,
        100.0 * wait_time_ms / SUM(wait_time_ms) OVER() AS pct
    FROM sys.dm_os_wait_stats
    WHERE wait_type NOT IN (
        -- Idle / benignos
        N'SLEEP_TASK', N'BROKER_TO_FLUSH', N'BROKER_TASK_STOP',
        N'CLR_AUTO_EVENT', N'CLR_MANUAL_EVENT', N'DISPATCHER_QUEUE_SEMAPHORE',
        N'FT_IFTS_SCHEDULER_IDLE_WAIT', N'HADR_FILESTREAM_IOMGR_IOCOMPLETION',
        N'HADR_WORK_QUEUE', N'LAZYWRITER_SLEEP', N'LOGMGR_QUEUE',
        N'ONDEMAND_TASK_QUEUE', N'REQUEST_FOR_DEADLOCK_SEARCH',
        N'RESOURCE_QUEUE', N'SERVER_IDLE_CHECK', N'SLEEP_DBSTARTUP',
        N'SLEEP_DBTASK', N'SLEEP_MASTERDBREADY', N'SLEEP_MASTERMDREADY',
        N'SLEEP_MASTERUPGRADED', N'SLEEP_MSDBSTARTUP', N'SLEEP_SYSTEMTASK',
        N'SLEEP_TEMPDBSTARTUP', N'SNI_HTTP_ACCEPT', N'SP_SERVER_DIAGNOSTICS_SLEEP',
        N'SQLTRACE_BUFFER_FLUSH', N'SQLTRACE_INCREMENTAL_FLUSH_SLEEP',
        N'WAIT_XTP_OFFLINE_CKPT_NEW_LOG', N'WAITFOR', N'XE_DISPATCHER_WAIT',
        N'XE_TIMER_EVENT', N'BROKER_EVENTHANDLER', N'CHECKPOINT_QUEUE',
        N'DBMIRROR_EVENTS_QUEUE', N'SQLTRACE_WAIT_ENTRIES',
        N'WAIT_XTP_CKPT_CLOSE'
    )
    AND wait_time_ms > 0
)
SELECT TOP 20
    wait_type,
    CAST(wait_s        AS DECIMAL(14,2)) AS [Wait Total (s)],
    CAST(resource_s    AS DECIMAL(14,2)) AS [Resource Wait (s)],
    CAST(signal_s      AS DECIMAL(14,2)) AS [Signal Wait (s)],
    waiting_tasks_count                  AS [Tasks],
    CAST(pct           AS DECIMAL(5,2))  AS [% Total]
FROM Waits
ORDER BY wait_s DESC;


-- ── 2. Pressão de CPU vs I/O (sinal alto = pressão de CPU / scheduler) ──────
SELECT
    CAST(
        100.0 * SUM(signal_wait_time_ms)
              / NULLIF(SUM(wait_time_ms), 0)
    AS DECIMAL(5,2)) AS [% Signal (CPU pressure)]
FROM sys.dm_os_wait_stats
WHERE wait_type NOT IN (
    N'SLEEP_TASK', N'LAZYWRITER_SLEEP', N'WAITFOR',
    N'REQUEST_FOR_DEADLOCK_SEARCH', N'XE_TIMER_EVENT'
);


-- ── 3. Waits ativos agora ────────────────────────────────────────────────────
SELECT
    r.session_id,
    r.wait_type,
    r.wait_time / 1000.0   AS [Wait (s)],
    r.blocking_session_id,
    r.status,
    SUBSTRING(st.text, (r.statement_start_offset/2)+1,
        ((CASE r.statement_end_offset
            WHEN -1 THEN DATALENGTH(st.text)
            ELSE r.statement_end_offset
          END - r.statement_start_offset)/2)+1) AS [SQL]
FROM sys.dm_exec_requests r
CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) st
WHERE r.wait_type IS NOT NULL
  AND r.session_id > 50  -- exclui sistema
ORDER BY r.wait_time DESC;
