-- OBJETIVO: diagnosticar sessões ativas, locks e wait events
-- PRÉ-REQUISITO: banco marketplace seedado
-- COMO USAR: psql -d marketplace -f 01-pg-stat-activity.sql

SELECT
    pid,
    usename,
    application_name,
    state,
    wait_event_type,
    wait_event,
    now() - query_start     AS duration,
    left(query, 100)        AS query_snippet
FROM pg_stat_activity
WHERE state != 'idle'
  AND pid != pg_backend_pid()
ORDER BY duration DESC NULLS LAST;

SELECT
    blocked.pid                         AS blocked_pid,
    blocked_activity.query              AS blocked_query,
    blocker.pid                         AS blocker_pid,
    blocker_activity.query              AS blocker_query,
    blocked.locktype,
    blocked.relation::regclass          AS locked_table
FROM pg_locks blocked
JOIN pg_stat_activity blocked_activity  ON blocked_activity.pid = blocked.pid
JOIN pg_locks blocker                   ON blocker.granted
                                       AND blocker.locktype = blocked.locktype
                                       AND blocker.relation = blocked.relation
JOIN pg_stat_activity blocker_activity  ON blocker_activity.pid = blocker.pid
WHERE NOT blocked.granted;

SELECT state, count(*) AS connections
FROM pg_stat_activity
GROUP BY state
ORDER BY connections DESC;
