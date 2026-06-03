/*
  Módulo 9 – Isolation Levels e Versioning
  Curso 02 – SQL Server Internals
  Testado em: SQL Server 2022, 2025

  Foco: RCSI vs SNAPSHOT, version store em tempdb, write skew, NOLOCK.
*/
USE [WideWorldImporters];
GO

-- ── Bloco 9.1: Isolation level corrente da sessão ─────────────────────────
SELECT
    session_id,
    transaction_isolation_level,
    CASE transaction_isolation_level
        WHEN 0 THEN 'Unspecified'
        WHEN 1 THEN 'ReadUncommitted'
        WHEN 2 THEN 'ReadCommitted (default)'
        WHEN 3 THEN 'Repeatable Read'
        WHEN 4 THEN 'Serializable'
        WHEN 5 THEN 'Snapshot'
    END AS [Isolation],
    login_name,
    host_name,
    program_name
FROM sys.dm_exec_sessions
WHERE session_id = @@SPID;


-- ── Bloco 9.2: RCSI / SNAPSHOT por database ──────────────────────────────
SELECT
    name                                  AS [Database],
    is_read_committed_snapshot_on         AS [RCSI ON],
    snapshot_isolation_state_desc         AS [Snapshot State]
FROM sys.databases
WHERE database_id > 4
ORDER BY name;


-- ── Bloco 9.3: Version store — tamanho total ──────────────────────────────
-- Leve (não enumera linha a linha)
SELECT
    reserved_space_kb / 1024.0       AS [Reservado MB],
    reserved_page_count
FROM sys.dm_tran_version_store_space_usage;


-- ── Bloco 9.4: Version store por database ────────────────────────────────
SELECT
    database_id,
    DB_NAME(database_id)             AS [Database],
    reserved_space_kb / 1024.0       AS [Reservado MB]
FROM sys.dm_tran_version_store_space_usage
ORDER BY reserved_space_kb DESC;


-- ── Bloco 9.5: Transações de snapshot ativas (mantendo versões "presas") ─
SELECT
    transaction_id,
    transaction_sequence_num,
    commit_sequence_num,
    is_snapshot,
    session_id,
    elapsed_time_seconds,
    max_version_chain_traversed
FROM sys.dm_tran_active_snapshot_database_transactions
ORDER BY elapsed_time_seconds DESC;


-- ── Bloco 9.6: Tempdb files atuais (importante para RCSI/SNAPSHOT) ───────
SELECT
    file_id,
    name,
    physical_name,
    size * 8 / 1024.0  AS [Size MB],
    type_desc
FROM tempdb.sys.master_files
WHERE type_desc = 'ROWS';


-- ── Bloco 9.7: Demo de bloqueio em READ COMMITTED vs RCSI ────────────────
/*
   Sessão A (writer):
       USE WideWorldImporters;
       BEGIN TRAN;
       UPDATE Sales.Customers
       SET DeliveryRun = 'DEMO'
       WHERE CustomerID = 1;
       -- não comite ainda

   Sessão B (reader):
       -- Verifique isolation level
       USE WideWorldImporters;
       SELECT CustomerID, DeliveryRun
       FROM Sales.Customers
       WHERE CustomerID = 1;
       -- Em RC padrão: bloqueada
       -- Em RCSI ON: retorna valor anterior commitado (não bloqueia)

   Limpar:
       Sessão A: ROLLBACK;
*/


-- ── Bloco 9.8: Demo de NOLOCK retornando linhas duplicadas ───────────────
/*
   Em ambiente com I/O e cargas concorrentes, scans com NOLOCK durante
   page splits podem ler a mesma linha duas vezes (ou pular).

   Não é facilmente reproduzível em ambiente quiesce — apresentado como aviso teórico.

   Para evidência prática: ver Itzik Ben-Gan / Paul Randal.
*/


-- ── Bloco 9.9: Habilitar SNAPSHOT no WideWorldImporters (caso seja LAB) ──
-- ATENÇÃO: rode somente em LAB, não em produção sem planejamento
/*
ALTER DATABASE WideWorldImporters SET ALLOW_SNAPSHOT_ISOLATION ON;

-- Agora qualquer sessão pode usar:
-- SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
*/


-- ── Bloco 9.10: Demo write skew em SNAPSHOT ──────────────────────────────
/*
   Premissa: tabela dbo.Conta(Id INT, Saldo MONEY)
       Id=1 com saldo R$ 100.

   Duas sessões em SNAPSHOT querem retirar R$ 60 cada uma (= total R$ 120).
   Em SERIALIZABLE, uma delas falharia. Em SNAPSHOT, podem ambas comitar,
   resultando em saldo NEGATIVO — sem que SQL Server reclame.

   Setup:
*/
IF OBJECT_ID('dbo.Conta','U') IS NOT NULL DROP TABLE dbo.Conta;
GO
CREATE TABLE dbo.Conta (Id INT PRIMARY KEY, Saldo MONEY);
INSERT INTO dbo.Conta VALUES (1, 100);
GO

/*
   Sessão A (não rode aqui — abra outra janela do SSMS):
       USE WideWorldImporters;
       SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
       BEGIN TRAN;
       DECLARE @s MONEY = (SELECT Saldo FROM dbo.Conta WHERE Id = 1);
       IF @s >= 60
           UPDATE dbo.Conta SET Saldo = Saldo - 60 WHERE Id = 1;
       -- não comita ainda

   Sessão B (outra janela):
       USE WideWorldImporters;
       SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
       BEGIN TRAN;
       DECLARE @s MONEY = (SELECT Saldo FROM dbo.Conta WHERE Id = 1);
       IF @s >= 60
           UPDATE dbo.Conta SET Saldo = Saldo - 60 WHERE Id = 1;
       COMMIT;

   Volte na Sessão A:
       COMMIT;
       -- Em SNAPSHOT, AQUI o SQL Server detecta UPDATE conflict (erro 3960)
       -- porque a linha foi modificada entre o BEGIN TRAN e o UPDATE.
       -- TESTE: o saldo final é 40 (uma transação venceu).

   Para WRITE SKEW REAL, precisaria de 2 linhas (ou predicate diferente)
   onde cada transação modifica linha diferente baseando-se na leitura conjunta.
*/

SELECT * FROM dbo.Conta;
GO

-- Cleanup
DROP TABLE dbo.Conta;
GO


-- ── Bloco 9.11: Anti-pattern check — uso de NOLOCK no plan cache ─────────
-- Identifica queries cacheadas com hint NOLOCK (anti-padrão comum)
SELECT TOP 30
    qs.execution_count,
    qs.total_elapsed_time / qs.execution_count AS [Avg Elapsed us],
    SUBSTRING(qt.text, qs.statement_start_offset/2 + 1,
        ((CASE qs.statement_end_offset
              WHEN -1 THEN DATALENGTH(qt.text)
              ELSE qs.statement_end_offset
          END - qs.statement_start_offset) / 2) + 1) AS [SQL]
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) qt
WHERE qt.text LIKE '%NOLOCK%'
   OR qt.text LIKE '%READUNCOMMITTED%'
ORDER BY qs.total_elapsed_time DESC;
