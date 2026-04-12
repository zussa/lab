/*
  03-missing-indexes.sql
  ─────────────────────────────────────────────────────────────────────────────
  Missing indexes sugeridos pelo optimizer — ordenados por impacto estimado.
  ATENÇÃO: sugestões são por query individual; avalie antes de criar índices.
  Regra de bolso: impact > 10.000 + seeks altos = candidato forte.
  ─────────────────────────────────────────────────────────────────────────────
*/

SELECT TOP 30
    DB_NAME(d.database_id)              AS [Database],
    OBJECT_NAME(d.object_id, d.database_id)
                                        AS [Tabela],
    d.equality_columns,
    d.inequality_columns,
    d.included_columns,
    s.user_seeks                        AS [Seeks],
    s.user_scans                        AS [Scans],
    s.last_user_seek                    AS [Último Seek],
    CAST(s.avg_total_user_cost
        * s.avg_user_impact
        * (s.user_seeks + s.user_scans) AS BIGINT)
                                        AS [Impacto Estimado],
    -- DDL sugerido (revise antes de executar!)
    'CREATE INDEX [IX_' + OBJECT_NAME(d.object_id, d.database_id)
        + '_' + REPLACE(ISNULL(d.equality_columns,'') + '_' + ISNULL(d.inequality_columns,''), ', ', '_')
        + '] ON ' + d.statement
        + ' (' + ISNULL(d.equality_columns,'')
        + CASE WHEN d.inequality_columns IS NOT NULL
               THEN CASE WHEN d.equality_columns IS NOT NULL THEN ', ' ELSE '' END
                    + d.inequality_columns
               ELSE '' END + ')'
        + CASE WHEN d.included_columns IS NOT NULL
               THEN ' INCLUDE (' + d.included_columns + ')'
               ELSE '' END + ';'        AS [DDL Sugerido]
FROM sys.dm_db_missing_index_details   d
JOIN sys.dm_db_missing_index_groups    g  ON g.index_handle      = d.index_handle
JOIN sys.dm_db_missing_index_group_stats s ON s.group_handle     = g.index_group_handle
WHERE d.database_id = DB_ID()  -- banco atual; remova para ver todos
ORDER BY [Impacto Estimado] DESC;
