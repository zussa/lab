# Problem Patterns — Alto Potencial de Captação

Problemas reais com diagnóstico não-óbvio e forte ressonância em ambientes médios/enterprise.
Ordenados por frequência + impacto no negócio.

---

## SQL Server

### PS-01: Parameter Sniffing Silencioso
**Ângulo:** "A SP roda em 80ms de manhã e 45s à tarde — ninguém entende por quê"
**Por que capta:** todo DBA já viu isso; o non-DBA acha que é "o banco sofrendo"
**Hook:** "Seu banco roda 500x mais rápido de manhã porque ele 'lembra' da consulta errada"
**Diagnóstico:** `sys.dm_exec_procedure_stats` — razão max/min_worker_time
**Solução não-óbvia:** Query Store + force plan; não RECOMPILE em produção crítica
**Cliente-alvo:** empresa com legado de SPs escritas sem parâmetros locais

---

### PS-02: NOLOCK como Padrão de Time
**Ângulo:** "O dev colocou NOLOCK em tudo e o relatório financeiro estava errado"
**Por que capta:** risco de compliance/auditoria — ressoa com gestores, não só DBAs
**Hook:** "O relatório dizia R$2.3M de receita. O real era R$1.9M. Diferença: WITH(NOLOCK)"
**Diagnóstico:** `sys.dm_exec_sql_text` buscando NOLOCK em planos ativos
**Solução não-óbvia:** RCSI no banco; não auditoria de queries
**Cliente-alvo:** fintech, e-commerce, qualquer empresa com relatórios críticos

---

### PS-03: Transaction Log Crescendo sem Parar
**Ângulo:** "O disco de log encheu às 3h — e ninguém sabia que havia uma transação aberta desde segunda"
**Por que capta:** todo mundo já teve disco cheio; a causa raiz (open transaction) é não-óbvia
**Hook:** "5 anos de backup de transaction log e o disco encheu em 6 horas. O culpado não era o banco"
**Diagnóstico:** `DBCC SQLPERF(LOGSPACE)` + `sys.dm_tran_active_transactions`
**Solução não-óbvia:** identificar e matar a transação; mudar recovery model só como última opção
**Cliente-alvo:** qualquer empresa com SQL Server on-prem ou VM Azure

---

### PS-04: Tempdb Bomba-Relógio
**Ângulo:** "O tempdb tem 94 arquivos porque cada DBA que passou adicionou um 'para otimizar'"
**Por que capta:** herança de má configuração — toda empresa com SQL Server velho tem isso
**Hook:** "Encontrei um tempdb com 94 data files. O servidor tinha 8 cores"
**Diagnóstico:** `sys.master_files` WHERE database_id = 2
**Solução não-óbvia:** arquivos = número de cores lógicos (máx 8); TF 1117/1118 obsoletos no 2016+
**Cliente-alvo:** empresa que herdou SQL Server sem DBA dedicado

---

### PS-05: Availability Group com Lag Silencioso
**Ângulo:** "O secondary estava 4 horas atrás e o failover virou catástrofe"
**Por que capta:** HA/DR é promessa; lag silencioso quebra a promessa sem ninguém saber
**Hook:** "O SLA dizia 99.9%. O secondary estava 4 horas atrás. A empresa descobriu no failover"
**Diagnóstico:** `sys.dm_hadr_database_replica_states` — redo_queue_size
**Solução não-óbvia:** alertar em redo_queue_size, não só em estado do AG
**Cliente-alvo:** empresa com AG mas sem monitoramento de lag

---

### PS-06: Missing Index Ignorado que Custa Caro
**Ângulo:** "A query de fechamento mensal levava 47 minutos. Um índice: 8 segundos"
**Por que capta:** resultado imediato e mensurável — perfeito para mostrar ROI de consultoria
**Hook:** "47 minutos para fechar o mês. Adicionei 1 índice. 8 segundos. Ninguém no time sabia que o optimizer estava pedindo isso"
**Diagnóstico:** `sys.dm_db_missing_index_details` — impact_column
**Solução não-óbvia:** índice covering com INCLUDE, não só nas colunas de filtro
**Cliente-alvo:** empresa com ERP legado sem DBA de performance

---

### PS-07: Deadlock em Loop sem Log
**Ângulo:** "A aplicação tinha retry automático e ninguém sabia que havia deadlock há meses"
**Por que capta:** deadlock silencioso = corrupção silenciosa de negócio
**Hook:** "A aplicação 'funcionava'. Só que ela refazia R$800 de transações por hora em silêncio"
**Diagnóstico:** Extended Events + `sys.event_log` no Azure SQL
**Solução não-óbvia:** ordem consistente de acesso a tabelas; nunca só aumentar timeout
**Cliente-alvo:** e-commerce, fintech, qualquer app transacional

---

### PS-08: Query Store Desabilitado em Produção
**Ângulo:** "A regressão de performance foi em sexta. Descoberta em segunda. Sem Query Store, sem evidência"
**Por que capta:** gestores entendem 'perdemos o final de semana investigando'; QS é solução de seguro
**Hook:** "A regressão foi na sexta. Sem Query Store, passamos o fim de semana no escuro"
**Diagnóstico:** `sys.databases` — is_query_store_on
**Solução não-óbvia:** habilitar QS + configurar max_storage_size e cleanup mode corretos
**Cliente-alvo:** qualquer empresa com SQL Server 2016+ sem QS ativo

---

## PostgreSQL

### PG-01: Autovacuum Atrasado em Tabela de Alta Escrita
**Ângulo:** "A tabela de events tinha 200M de linhas mortas e o autovacuum nunca alcançava"
**Por que capta:** Postgres em produção tem isso; a maioria não monitora dead tuples
**Hook:** "A query que retornava 1000 linhas lia 40M. O autovacuum estava 3 dias atrás"
**Diagnóstico:** `pg_stat_user_tables` — n_dead_tup, last_autovacuum
**Solução não-óbvia:** autovacuum_vacuum_cost_delay por tabela; não só ajuste global
**Cliente-alvo:** startup com Postgres gerenciado (RDS, Cloud SQL, Neon) sem tuning

---

### PG-02: Bloat de Índice Silencioso
**Ângulo:** "O índice tinha 40GB mas os dados tinham 8GB — e a query estava fazendo index scan de 40GB"
**Por que capta:** resultado visível (disco + performance) com solução concreta (REINDEX CONCURRENTLY)
**Hook:** "Índice de 40GB em tabela de 8GB. 3 REINDEX CONCURRENTLY depois: 8.2GB e query 4x mais rápida"
**Diagnóstico:** `pgstattuple` extension — bloat_ratio
**Solução não-óbvia:** REINDEX CONCURRENTLY online; nunca REINDEX que bloqueia
**Cliente-alvo:** empresa com Postgres legado sem rotina de manutenção

---

### PG-03: Connection Pooling Ausente Estourando o Limite
**Ângulo:** "A aplicação tinha 2000 conexões em 'idle'. O banco aceitava 200"
**Por que capta:** todo dev já viu "too many connections"; a solução (PgBouncer/pgpool) não é óbvia
**Hook:** "2000 conexões abertas no Postgres. 1990 estavam idle. E o banco caindo todo dia"
**Diagnóstico:** `pg_stat_activity` — state, wait_event_type
**Solução não-óbvia:** PgBouncer em transaction mode; não só aumentar max_connections
**Cliente-alvo:** startup com app Node/Python sem connection pool configurado

---

### PG-04: JSONB sem Índice GIN
**Ângulo:** "O campo JSONB parecia rápido em dev (100 linhas). Em prod (50M linhas) — sequential scan"
**Por que capta:** JSONB é moderno e popular; o índice GIN é pouco conhecido
**Hook:** "50M de linhas de JSONB. Sem índice GIN: 8 segundos. Com índice GIN: 4ms"
**Diagnóstico:** `EXPLAIN (ANALYZE, BUFFERS)` — procurar Seq Scan em coluna jsonb
**Solução não-óbvia:** `CREATE INDEX CONCURRENTLY ON tabela USING GIN (coluna)` para @> queries
**Cliente-alvo:** startup que migrou de MongoDB para Postgres e trouxe padrões JSONB

---

### PG-05: Lock Escalation em ALTER TABLE Online
**Ângulo:** "Adicionamos uma coluna em produção. O site ficou offline 20 minutos"
**Por que catak:** ALTER TABLE com lock é clássico — a solução online é pouco conhecida
**Hook:** "ALTER TABLE em tabela de 80M linhas em produção. 20 minutos de lock. Nunca mais"
**Diagnóstico:** `pg_locks` + `pg_stat_activity` durante a operação
**Solução não-óbvia:** `pg_repack` ou processo de migration em 3 fases sem lock
**Cliente-alvo:** qualquer empresa que faz deploy com migration de schema

---

## Problemas Cross-Platform (SQL Server + PostgreSQL)

### CP-01: Backup sem Teste de Restore
**Ângulo:** "O backup existia há 3 anos. Quando precisou restaurar — arquivo corrompido"
**Por que capta:** risco máximo, impacto emocional, todo gestor entende
**Hook:** "3 anos de backup todo dia. No dia que precisou: 'RESTORE failed. The backup set holds a backup of a database other than the existing database'"
**Diagnóstico:** Verificar com RESTORE VERIFYONLY; checar compatibilidade de versão
**Solução:** processo de restore test automatizado mensal; não só backup
**Cliente-alvo:** QUALQUER empresa com banco de dados em produção

---

### CP-02: Monitoramento Reativo vs Proativo
**Ângulo:** "O alerta chegou quando o banco já tinha caído — não quando estava indo caer"
**Por que capta:** ressoa com gestores cansados de ser acordados às 3h
**Hook:** "O alerta chegou às 3h14. O problema começou às 22h30. A janela para prevenir tinha 4h30"
**Diagnóstico:** métricas de tendência: crescimento de wait time, uso de disco, conexões ativas
**Solução:** alertar em tendência, não só em threshold; predição vs reação
**Cliente-alvo:** empresa crescendo que está "apagando incêndio" todo semana
