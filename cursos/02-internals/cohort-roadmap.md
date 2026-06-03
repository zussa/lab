# Cohort Roadmap – SQL Server Internals

**Formato:** 8 semanas · 1 sessão live por semana (2h) · turma fechada (8–15 alunos)

---

## Semana 0 — Kickoff (1h, opcional)

**Antes da semana 1.** Pode ser gravada e disponibilizada por 90 dias.

- Apresentação do instrutor e dos alunos (1 dor de produção atual de cada)
- Setup do lab Docker (SQL Server 2025 + WideWorldImporters)
- Visão geral da apostila + como estudar entre sessões
- Discord da turma + canal #q-a + canal #casos-de-produção
- Alinhamento de expectativas (não é curso de receitas; tempo de estudo individual ~3-4h/semana)

**Entregável do aluno antes da semana 1:** lab rodando + script `01-arquitetura-historia.sql` executado.

---

## Semana 1 — História + Arquitetura Geral

**Capítulo da apostila:** Módulo 1
**Script:** `01-arquitetura-historia.sql`

### Conteúdo live (90min)
- Linha do tempo Sybase → SQL Server 2025 (com inflexões: 7.0 rewrite, 2005 SQLOS, 2012 Columnstore, 2014 Hekaton, 2017 Linux, 2025 Vector)
- Camadas do motor: Protocol → Relational → Storage → SQLOS → OS
- Por que SQL Server é o que é (decisões históricas com impacto hoje)
- Demo: navegação por SERVERPROPERTY e DMVs do sistema

### Discussão (30min)
- "Que features do SQL Server 2022/2025 ninguém da turma usa, e por quê?"

### Entregável do aluno até semana 2
- Exercício 1: `01-decifrar-wait-stats.md` — diagnóstico inicial do ambiente próprio

---

## Semana 2 — SQLOS

**Capítulo:** Módulo 2 · **Script:** `02-sqlos-schedulers.sql`

### Live
- Por que SQLOS existe (cooperative scheduling vs preemptive do Windows)
- Schedulers, workers, tasks, requests
- NUMA: hard vs soft, MAXDOP e cost threshold
- Estados do worker (RUNNING / RUNNABLE / SUSPENDED) e modelo Wait/Queue
- Signal_wait_time como sinal de CPU pressure

### Cenário discutido
- "CPU 100% e nenhuma query óbvia no top CPU" — diagnóstico via schedulers + runnable queue

### Entregável até semana 3
- Análise dos schedulers do ambiente próprio (qual NUMA node, distribuição RUNNABLE, signal wait %)

---

## Semana 3 — Memory Architecture

**Capítulo:** Módulo 3 · **Script:** `03-memory-buffer-pool.sql`

### Live
- Memory clerks: quem consome o quê
- Buffer pool, PLE — desmistificando o "threshold 300"
- Plan cache: bloat por queries não parametrizadas
- Memory grants e RESOURCE_SEMAPHORE
- Lock memory + lock escalation
- Lazywriter vs checkpoint vs eager writes

### Cenário
- "Timeouts intermitentes sob carga" — análise de memory grants pendentes

### Entregável até semana 4
- Exercício 2: `02-mapear-buffer-pool.md` — mapa de buffer pool do lab

---

## Semana 4 — Storage Internals

**Capítulo:** Módulo 4 · **Script:** `04-storage-pages-extents.sql`

### Live
- Página de 8KB: estrutura interna (header, slot array, row data)
- Extents uniform vs mixed (e por que mixed foi desativado em 2016+)
- Allocation maps: PFS, GAM, SGAM, IAM
- DBCC PAGE e DBCC IND — inspeção física
- Allocation units: IN_ROW, ROW_OVERFLOW, LOB
- Tempdb contention (PFS hotspots) + mitigação

### Cenário
- "PAGELATCH_UP em 2:1:1" — diagnóstico PFS no tempdb

### Entregável até semana 5
- Diagnóstico de tempdb contention no ambiente próprio (ou simulado no lab)

---

## Semana 5 — Indexes (B-tree + Columnstore + Hekaton)

**Capítulos:** Módulos 5 + 6 · **Scripts:** `05-index-btree-heap.sql`, `06-index-columnstore-hekaton.sql`
**Leitura prévia obrigatória:** módulo 5 lido **antes** da live.

### Live (sessão dupla — 2h corridas)
- Heap vs clustered: estrutura física, lookups, forwarded records
- B-tree: page splits good vs bad, fillfactor com critério
- Fragmentação logical vs physical — quando importa
- REBUILD vs REORGANIZE: trade-offs reais (log, online, blocking)
- **Columnstore:** row groups, segments, delta store, tuple mover
- **Hekaton:** memory-optimized tables, hash vs range, sem locks/latches
- Quando usar cada um (e quando não)

### Cenário
- "Tabela cresce 10x em log durante UPDATE" — page splits ruins

### Entregável até semana 6
- Exercício 3: `03-page-split-induzido.md` — induzir e medir page splits

---

## Semana 6 — Transaction Log + Locking/Latching

**Capítulos:** Módulos 7 + 8 · **Scripts:** `07-log-recovery.sql`, `08-locking-latches.sql`
**Leitura prévia obrigatória:** módulo 7 lido antes da live.

### Live (sessão dupla)
- **Log:** WAL invariante, VLFs (fragmentação), LSN, log_reuse_wait_desc
- Recovery models: SIMPLE / FULL / BULK_LOGGED + impactos
- Checkpoints automatic vs indirect
- Crash recovery: analysis → redo → undo
- **Locking:** modos (S, X, U, IS, IX, SIX, Sch-S, Sch-M)
- Granularidade e escalation (≥5000 locks)
- Latches: PAGELATCH vs PAGEIOLATCH vs LATCH_EX
- Blocking chains + deadlocks (system_health xevent)

### Cenário
- "Log full em produção às 3h da manhã" — análise rápida de log_reuse_wait_desc

### Entregável até semana 7
- Exercício 4: `04-deadlock-controlado.md` — induzir e ler deadlock graph

---

## Semana 7 — Isolation Levels e Versioning

**Capítulo:** Módulo 9 · **Script:** `09-isolation-rcsi-snapshot.sql`

### Live
- 4 níveis ANSI: READ UNCOMMITTED, RC, RR, SERIALIZABLE
- Anomalias: dirty read, non-repeatable read, phantom read, write skew
- Por que NOLOCK pode retornar linhas duplicadas (page splits durante scan)
- RCSI: snapshot por statement; impacto em tempdb
- SNAPSHOT: snapshot por transação; update conflicts
- Version store: dimensionamento, monitoramento
- Decisão: qual usar em OLTP vs relatório vs auditoria

### Cenário
- "RCSI habilitado e tempdb explodiu" — análise de version store

### Entregável até semana 8
- Avaliação do isolamento usado no ambiente próprio + recomendação técnica

---

## Semana 8 — Query Processing Pipeline + Encerramento

**Capítulo:** Módulo 10 · **Script:** `10-query-pipeline.sql`

### Live (parte 1 — 60min)
- Pipeline: Parse → Algebrize → Optimize → Execute
- Optimizer cost-based: transformation rules, search phases
- Estatísticas: histogram, density, sampling, auto-update threshold
- Cardinality Estimator: legacy / 2014 / 150
- Plan cache, compile, recompile triggers
- Estimated vs Actual: gap como sinal diagnóstico

### Apresentação do projeto final (60min)
- Cada aluno apresenta seu diagnóstico (15min cada — turmas de até 4 alunos por sessão; outras turmas: 2 sessões de fechamento)
- Discussão coletiva: como aplicar no ambiente real

### Entregável final
- `05-projeto-final-diagnostico.md` — relatório técnico do ambiente próprio (template fornecido)

---

## Pós-curso (90 dias)

- Discord da turma aberto para Q&A
- 1 call 1:1 de 45min com o instrutor (revisão do projeto final + carreira)
- Pack de 30+ scripts diagnóstico (bônus)
- Desconto de 30% no próximo curso (`03-performance-tuning`)

---

## Carga horária resumida

| Atividade | Horas |
|---|---|
| Sessões live (8 × 2h) | 16h |
| Kickoff opcional | 1h |
| Estudo individual (~3h/semana × 8) | 24h |
| Exercícios (4 × ~1.5h) | 6h |
| Projeto final | 6-10h |
| **Total estimado** | **~55-60h** |
