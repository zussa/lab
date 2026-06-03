# Apostila – SQL Server Internals
### Curso 02 | Série Performance & Tuning | Banco: WideWorldImporters

> Esta apostila não substitui os livros de Bob Ward, Kalen Delaney ou Korotkevitch. Substitui sim a **sequência didática genérica** desses livros por um percurso enxuto orientado a diagnóstico de produção.

---

## Como ler esta apostila

- Leia sequencialmente. A ordem dos módulos não é arbitrária: cada módulo apoia o próximo (waits → SQLOS → memory → storage → indexes → log → locking → isolation → query pipeline).
- Cada capítulo termina com exercícios sem solução. Faça-os mesmo se a solução parecer óbvia — a maioria dos erros em diagnóstico vem de "parecer óbvio".
- Os scripts em `scripts/NN-*.sql` executam contra o WideWorldImporters em SQL Server 2022 ou 2025. Rode bloco por bloco no SSMS (F5 com seleção).
- Cenários de produção ao final de cada capítulo são **reais**, anonimizados. Estude-os como estudo de caso, não como receita.

---

## Capítulo 1 – História e Arquitetura Geral

### 1.1 Por que a história importa

Saber que o SQL Server tem origem no Sybase importa porque explica decisões de design que ainda afetam diagnóstico hoje. SQLOS, por exemplo, só existe porque o cooperative scheduling foi a alternativa pragmática ao preemptive scheduling do Windows quando o Microsoft engineering decidiu não depender mais do Sybase em 1998. Hoje você lê schedulers no `sys.dm_os_schedulers` porque uma decisão de 1995 forçou um novo storage engine em 1998.

### 1.2 Linha do tempo (com inflexões críticas)

| Versão | Ano | Inflexão |
|---|---|---|
| Sybase SQL Server | 1989 | Origem; código compartilhado Microsoft/Sybase |
| 4.21 (Microsoft only) | 1993 | Primeira versão SQL Server "standalone" da Microsoft |
| 6.0 / 6.5 | 1995-96 | Última geração com base Sybase ainda visível |
| **7.0 ("Sphinx")** | **1998** | **Rewrite total do storage engine. Páginas 8KB (eram 2KB), B-tree moderno, nova allocation structure.** |
| 2000 | 2000 | Mainstream enterprise; T-SQL maduro |
| **2005 ("Yukon")** | **2005** | **SQLOS, ALTER INDEX (vs DBCC INDEXDEFRAG), DMVs (sys.dm_*), Database Mirroring** |
| 2008 / 2008 R2 | 2008-10 | Data compression, Resource Governor, PowerPivot |
| 2012 ("Denali") | 2012 | **Columnstore read-only, AlwaysOn AG, Sequences, FILETABLE** |
| 2014 | 2014 | **In-Memory OLTP (Hekaton), Clustered Columnstore, novo Cardinality Estimator** |
| 2016 | 2016 | **Query Store, R Services, JSON, RLS, Always Encrypted, Stretch DB** |
| 2017 | 2017 | **Linux + Docker** (mesma engine), Adaptive Query Processing |
| 2019 | 2019 | Big Data Clusters, **Intelligent Query Processing** (Batch Mode on Rowstore, Memory Grant Feedback) |
| 2022 | 2022 | **Ledger** (blockchain), Link to Azure SQL MI, **Parameter Sensitive Plan optimization** |
| 2025 | 2025 | **Vector search nativo**, novas otimizações do CE 200, observability aprimorada |

### 1.3 Arquitetura macro

```
┌────────────────────────────────────────────────────────┐
│  Aplicação cliente                                     │
│  (ADO.NET, ODBC, JDBC, ssms, sqlcmd)                   │
└──────────────────────────┬─────────────────────────────┘
                           │ TDS (Tabular Data Stream)
                           ▼
┌────────────────────────────────────────────────────────┐
│ Protocol Layer (Net-Libraries: TCP/IP, Named Pipes)    │
└──────────────────────────┬─────────────────────────────┘
                           ▼
┌────────────────────────────────────────────────────────┐
│ Relational Engine (Query Processor)                    │
│   Parser → Algebrizer → Optimizer → Executor           │
│   Plan cache · Statistics · Query Store                │
└──────────────────────────┬─────────────────────────────┘
                           ▼
┌────────────────────────────────────────────────────────┐
│ Storage Engine                                         │
│   Access methods · Buffer Manager · Transaction Manager│
│   Lock Manager · Log Manager · Plan Cache              │
└──────────────────────────┬─────────────────────────────┘
                           ▼
┌────────────────────────────────────────────────────────┐
│ SQLOS                                                  │
│   Scheduler · Memory · I/O · Synchronization · Workers │
└──────────────────────────┬─────────────────────────────┘
                           ▼
┌────────────────────────────────────────────────────────┐
│ Windows / Linux Kernel                                 │
└────────────────────────────────────────────────────────┘
```

A separação em camadas não é apenas didática — cada camada tem DMVs próprias. Diagnóstico começa identificando **em que camada** o problema mora.

### 1.4 Por que SQL Server é como é

Algumas decisões parecem estranhas até você entender o contexto histórico:

- **Tempdb único por instância:** decisão de 1998 quando hardware era homogêneo. Hoje é a maior fonte de contenção, mitigada por múltiplos data files (trace flag 1118 default a partir de 2016).
- **Página de 8KB:** escolhida em 1998 como compromisso entre tamanho de I/O e granularidade de lock. Mudar quebraria backups e replicação de 25 anos.
- **Cooperative scheduling do SQLOS:** Windows não permite controle fino do scheduler para processos user-mode; SQLOS é "OS dentro do OS".
- **Não há "shared disk" multi-master:** decisão arquitetural — clusters compartilham storage apenas no FCI (failover, não simultâneo). AG resolve isso por replicação lógica.

### 1.5 Script: `01-arquitetura-historia.sql`

O script explora:
- Identificação da versão exata (build, edição, SP/CU) via `SERVERPROPERTY`
- Configurações da instância (sys.configurations) — baseline
- DLLs carregadas (sys.dm_os_loaded_modules) — útil para identificar serviços externos (R, Python, columnstore)
- Bancos do sistema e seu papel
- Tamanho aproximado em disco

### 1.6 Exercícios

1. Execute `SELECT @@VERSION` no seu ambiente de produção e decifre componente por componente: produto, edição, build number, OS. Procure o build no [SQL Server Build List](https://sqlserverbuilds.blogspot.com/) e identifique qual CU está aplicado.
2. Compare `sys.configurations` do seu ambiente com a configuração default. Liste 3 settings divergentes e tente justificar tecnicamente por que foram alterados.
3. Liste todas as features de SQL Server 2014+ que **não** são usadas na sua produção. Para cada uma, escreva em uma linha por que sua empresa nunca adotou.

### 1.7 Cenário de produção

**Cliente:** SaaS B2B, ~80 instâncias SQL Server 2014–2022 em prod, Azure VMs.
**Sintoma:** auditoria interna pediu "lista de features depreciadas em uso".
**Diagnóstico:** consulta em todas as instâncias por `sys.dm_db_index_usage_stats` cruzando com sys.indexes (lookup de heap), `sys.deprecated_features` (existe), e padrões em scripts de migração.
**Achado relevante:** 60% das instâncias ainda usavam SQL Profiler em produção (deprecated desde 2012); migração para Extended Events virou prioridade.
**Lição:** mesmo features formalmente suportadas têm "data de validade" prática. Conhecer a história ajuda a antecipar substituições.

---

## Capítulo 2 – SQLOS

### 2.1 Por que SQLOS existe

Em 2005, a engenharia da Microsoft enfrentou um problema: o scheduler do Windows é preemptive (o OS interrompe processos arbitrariamente). Isso é bom para sistemas gerais, péssimo para um SGBD que precisa de previsibilidade. Cada chamada de query envolve seções críticas, latches, locks — se o Windows tirar a CPU no meio, o overhead é absurdo.

A solução: **cooperative scheduling**. Cada worker do SQL Server cede a CPU voluntariamente em pontos seguros (`yield`). SQLOS é a camada que implementa isso. É literalmente um sistema operacional rodando dentro do processo `sqlservr.exe`.

### 2.2 Componentes

```
┌─────────────────────────────────────────────┐
│ SQLOS                                       │
│                                             │
│   Schedulers (1 por CPU lógica)             │
│     └─ Workers (≈max worker threads)        │
│         └─ Tasks                            │
│             └─ Requests (do cliente)        │
│                                             │
│   Nodes (NUMA)                              │
│     └─ Schedulers (atribuídos a nodes)      │
│                                             │
│   Memory Manager · I/O Manager              │
│   Synchronization (latches, spinlocks)      │
└─────────────────────────────────────────────┘
```

- **Scheduler:** unidade de despacho. 1 scheduler por CPU lógica visível ao SQL Server (sys.dm_os_schedulers).
- **Worker:** thread do SO (Windows thread ou pthread no Linux) atribuída a um scheduler. Quantidade limitada por `max worker threads` (configuração; default calculado).
- **Task:** unidade de trabalho. 1 request pode gerar várias tasks (paralelismo).
- **Request:** o que o cliente pediu (uma execução).

### 2.3 Estados do worker (modelo Wait/Queue)

Todo worker está em um dos 3 estados:

| Estado | Significado | Onde ver |
|---|---|---|
| RUNNING | Executando na CPU agora | sys.dm_os_schedulers (current_workers_count, runnable_tasks_count = 0 para esse worker) |
| RUNNABLE | Pronto, esperando CPU | sys.dm_os_workers (state = 'RUNNABLE'), runnable_tasks_count > 0 no scheduler |
| SUSPENDED | Esperando recurso (lock, latch, I/O) | sys.dm_os_waiting_tasks (com wait_type) |

**Ciclo:** RUNNING → (cede CPU porque precisa de recurso) → SUSPENDED → (recurso disponível) → RUNNABLE → (chega na vez na fila) → RUNNING.

### 2.4 Wait time vs Signal wait time

Quando uma task fica em estado SUSPENDED + RUNNABLE:

- **Resource wait time:** tempo em SUSPENDED (esperando o recurso)
- **Signal wait time:** tempo em RUNNABLE (recurso liberado, mas CPU ainda não disponível)

`sys.dm_os_wait_stats` reporta ambos: `wait_time_ms` (total) e `signal_wait_time_ms`.

**Regra de ouro:**
- **signal_wait_time_ms / wait_time_ms > 25%** sustentado = pressão de CPU (workers esperando para rodar)
- < 10% = não há CPU pressure, gargalo é o recurso em si

### 2.5 NUMA

Em servidores multi-socket, RAM é fisicamente próxima de cada socket. Acessar memória "do outro socket" custa caro (NUMA-remote vs NUMA-local).

SQL Server detecta NUMA hardware automaticamente. `sys.dm_os_nodes` mostra os nodes.

- **Hard NUMA:** detectado do hardware
- **Soft NUMA:** SQL Server cria nodes adicionais por software (default em 2016+ quando ≥8 CPUs por hard NUMA node). Distribui carga e estruturas (buffer pool, plan cache) por node.

**Impacto prático:**
- PLE (Page Life Expectancy) precisa ser lido **por NUMA node**, não global (`sys.dm_os_performance_counters` com `Buffer Node`)
- MAXDOP deve respeitar o tamanho do NUMA node (regra geral: ≤ schedulers por node)
- Soft NUMA pode reduzir CMEMTHREAD contention em plan cache

### 2.6 Diagnóstico prático

**Pergunta diagnóstica padrão:** "CPU está em 80%. É carga real ou contenção?"

Resposta vem de 3 fontes:

1. **Signal wait %** em `sys.dm_os_wait_stats`: se > 25%, há mais tasks RUNNABLE do que CPU disponível
2. **Runnable tasks** em `sys.dm_os_schedulers`: se runnable_tasks_count > 0 sustentado, fila crescendo
3. **Top consumers** em `sys.dm_exec_query_stats` por total_worker_time

Se signal_wait é baixo mas CPU alta, gargalo é CPU genuíno (queries pesadas). Se signal_wait é alto, threads competindo por CPU (excesso de paralelismo, MAXDOP errado, queries simples demais paralelizando).

### 2.7 Cenário de produção

**Cliente:** e-commerce, Black Friday.
**Sintoma:** CPU em 95% sustentado, latência subindo. Top CPU não mostra query gigante — várias queries pequenas dominam.
**Diagnóstico:** signal_wait_time = 45% do wait time total. Conclusão: contenção, não carga.
**Raiz:** MAXDOP = 0 (ilimitado) com cost threshold em 5 (default). Queries pequenas paralelizando em servidor de 48 CPUs com 6 NUMA nodes. Cada query usando 8+ threads para nada.
**Mitigação imediata:** MAXDOP = 8 (= schedulers por NUMA node), cost threshold = 50.
**Resultado:** CPU caiu para 60%, latência normalizou em 5min.

### 2.8 Exercícios

1. Rode o script `02-sqlos-schedulers.sql` no lab. Identifique: quantos schedulers visíveis, quantos hidden, quantos NUMA nodes. Calcule o signal_wait % do ambiente.
2. Simule pressão de CPU: abra 50 conexões executando query CPU-bound em loop. Veja `runnable_tasks_count` crescer no scheduler. Cancele e veja voltar a zero.
3. Se sua produção tem MAXDOP = 0, justifique tecnicamente. Se tem MAXDOP customizado, justifique o número escolhido.

---

## Capítulo 3 – Memory Architecture

### 3.1 O modelo

SQL Server gerencia sua própria memória — não confia 100% no OS. A memória é alocada e distribuída via **Memory Manager**, que aloca para diversos consumidores chamados **Memory Clerks**.

```
sqlservr.exe (memória total)
    │
    ├─ Buffer Pool (BPool / database pages cache)
    │
    ├─ Plan Cache (CACHESTORE_SQLCP, CACHESTORE_OBJCP)
    │
    ├─ Lock Manager (OBJECTSTORE_LOCK_MANAGER)
    │
    ├─ Connection Memory
    │
    ├─ Workspace / Memory Grants (queries pedem para sorts, hashes)
    │
    ├─ CLR (se ativo)
    │
    ├─ In-Memory OLTP (XTP — Hekaton)
    │
    └─ Outros clerks (>30 tipos)
```

Tudo é visível em `sys.dm_os_memory_clerks`.

### 3.2 Buffer Pool

O coração: páginas de 8KB de databases ficam em cache. Quando uma query precisa de dados, lê de buffer pool (rápido) ou força I/O do disco (lento, gerando `PAGEIOLATCH_*`).

**Mecânicas:**
- **Page Life Expectancy (PLE):** tempo médio (em segundos) que uma página fica em buffer pool antes de ser descartada. Caiu = pressão. Subiu = folga.
- **Mito do PLE 300:** o threshold "PLE > 300" vem de uma recomendação de 2006, quando RAM era 4-8 GB. Hoje, com 256 GB de buffer pool, PLE de 300 indica problema severo. Fórmula moderna: PLE saudável ≈ `(buffer pool em GB / 4) * 300`.
- **NUMA:** PLE deve ser lido **por node** via `Buffer Node` counter — média global engana.

### 3.3 Plan Cache

Planos de execução compilados ficam em cache para reuso. Quando o mesmo SQL chega de novo, o optimizer pula o trabalho.

**Tipos de plan cache (clerks):**
- `CACHESTORE_SQLCP`: ad-hoc e prepared SQL (a maioria das queries dinâmicas)
- `CACHESTORE_OBJCP`: stored procedures, functions, triggers
- `CACHESTORE_PHDR`: parsed plans (algebrizer output)
- `CACHESTORE_XPROC`: extended stored procedures

**Problemas comuns:**
- **Plan cache bloat:** queries não parametrizadas geram milhões de planos quase idênticos. Sintoma: `CACHESTORE_SQLCP` consome dezenas de GB.
- **Mitigação:** `optimize for ad hoc workloads` (configuração; armazena só o stub na primeira execução), parametrização forçada (parameterization = FORCED — cuidado), revisar app para usar parameters.

### 3.4 Memory Grants

Queries com SORT, HASH JOIN, HASH AGGREGATE pedem memória "workspace" do executor. Se memória disponível < demanda, query fica em fila esperando.

- **Wait type:** `RESOURCE_SEMAPHORE` (pequeno grant), `RESOURCE_SEMAPHORE_QUERY_COMPILE` (compilação)
- **DMV:** `sys.dm_exec_query_memory_grants` (running) + `sys.dm_exec_query_resource_semaphores` (estado)
- **Default behavior:** estimativa do optimizer baseada em estatísticas. Erro de cardinalidade → grant errado → ou desperdiça (overgrant) ou spilla pro tempdb (undergrant)
- **Memory Grant Feedback** (2017+, IQP): runtime ajusta o grant pelas execuções anteriores

### 3.5 Lock Memory

Cada lock consome ~96 bytes (estrutura interna). Em transações que tomam muitos locks (DELETE/UPDATE em massa), a memória cresce rápido.

**Lock escalation:** quando uma transação acumula ≥5000 locks em uma tabela (ou usa ≥40% da memória disponível para locks), SQL Server escala para um **lock de objeto** (table-level). Trade-off: menos memória, mas bloqueia mais.

**Diagnóstico:** `OBJECTSTORE_LOCK_MANAGER` em sys.dm_os_memory_clerks.

### 3.6 Lazywriter, Checkpoint, Eager Writes

Como dirty pages voltam para disco:

| Mecanismo | Quando atua | O que faz |
|---|---|---|
| Lazywriter | Quando free pages < threshold | Escolhe páginas LRU clean para descartar; flush dirty se preciso |
| Checkpoint | Periódico (automatic ou indirect) | Escreve todas as dirty pages até o ponto (mantém recovery rápido) |
| Eager writes | Em operações grandes minimally-logged (BULK INSERT, CREATE INDEX) | Flush antes do commit para evitar enxurrada |

### 3.7 Script `03-memory-buffer-pool.sql`

Explora:
- Top 20 memory clerks por consumo
- Buffer pool por database (qual DB está dominando o cache)
- PLE por NUMA node
- Top queries por memory grant pendente
- Plan cache: top stores, bloat detection (planos com use_count = 1)

### 3.8 Cenário de produção

**Cliente:** ERP industrial, SQL Server 2019 com 128 GB RAM.
**Sintoma:** timeouts intermitentes durante fechamento mensal. Sem padrão claro de horário.
**Sinal de alarme:** `RESOURCE_SEMAPHORE` aparecendo no top waits durante o fechamento.
**Diagnóstico:** consulta a `sys.dm_exec_query_memory_grants` durante incidente mostrou 30+ queries pendentes pedindo > 4 GB cada. Total de memória reservada estourava o `max workspace memory`.
**Raiz:** query do fechamento usava `OPTION (MAXDOP 0)` + estimativa de cardinalidade inflada (estatística antiga) → grant de 12 GB. Várias execuções simultâneas esgotavam a quota.
**Correção:**
1. UPDATE STATISTICS WITH FULLSCAN nas 4 tabelas pivot
2. Query hint `OPTION (MAX_GRANT_PERCENT = 25)`
3. Memory Grant Feedback já corrigia auto após algumas execuções

### 3.9 Exercícios

1. Rode `03-memory-buffer-pool.sql`. Identifique o database que mais ocupa buffer pool. É o esperado?
2. Conecte 20 sessões simultâneas executando `SELECT * FROM Sales.Orders ORDER BY OrderID` (sem índice por OrderID). Veja memory grants e wait `RESOURCE_SEMAPHORE`.
3. Para seu ambiente: calcule o PLE saudável esperado dado a quantidade de RAM. Compare com o PLE real (por NUMA node).

---

## Capítulo 4 – Storage Internals

### 4.1 Página de 8KB

A unidade fundamental do SQL Server. Tudo é página: dados, índices, IAM, allocation maps, system pages.

Estrutura física:

```
┌─────────────────────────────────────────────────────┐
│ Page Header (96 bytes)                              │
│   PageID · PageType · LSN · ObjectID · IndexID      │
│   FreeData · FreeCount · ReservedCount · Level...   │
├─────────────────────────────────────────────────────┤
│ Row Data (cresce de cima para baixo)                │
│   ┌──────────────┐                                  │
│   │ Slot 0: row  │                                  │
│   └──────────────┘                                  │
│   ┌──────────────┐                                  │
│   │ Slot 1: row  │                                  │
│   └──────────────┘                                  │
│   ...                                               │
│                                                     │
│   (espaço livre)                                    │
│                                                     │
├─────────────────────────────────────────────────────┤
│ Row Offset Array (cresce de baixo para cima)        │
│   [Slot N offset, Slot N-1 offset, ..., Slot 0]     │
└─────────────────────────────────────────────────────┘
```

- **Header:** 96 bytes fixos
- **Row data:** até 8060 bytes utilizáveis (8192 – 96 – overhead variável)
- **Linhas que excedem 8060:** vão para LOB ou ROW_OVERFLOW (allocation units separadas)

### 4.2 Tipos de página

| Tipo | Função |
|---|---|
| Data page (type 1) | Linhas de tabela (heap ou clustered leaf) |
| Index page (type 2) | Páginas de B-tree (non-leaf de clustered ou nonclustered) |
| Text/Image page (type 3, 4) | LOB data |
| Sort page (type 7) | Resultados intermediários de sort/hash |
| GAM page (type 8) | Global Allocation Map |
| SGAM page (type 9) | Shared GAM |
| IAM page (type 10) | Index Allocation Map |
| PFS page (type 11) | Page Free Space |
| Boot page (type 13) | Página única por database (página 9 do file 1) |
| File header (type 15) | Página 0 de cada arquivo |
| Allocation page (type 16) | Differential changed map, etc |

### 4.3 Extents

8 páginas contíguas formam um **extent** (64 KB).

- **Uniform extent:** todas as 8 páginas pertencem ao mesmo objeto
- **Mixed extent:** páginas distribuídas entre vários objetos pequenos (mecanismo antigo de otimização para tabelas pequenas)
- **Desde SQL Server 2016+:** mixed extents desativadas por padrão (trace flag 1118 implícito) — todas as alocações são uniform desde o início. Reduz contenção de SGAM no tempdb.

### 4.4 Allocation maps

Como SQL Server sabe quais páginas estão alocadas e quais livres:

| Mapa | Granularidade | Cobertura |
|---|---|---|
| **PFS** (Page Free Space) | 1 byte por página (info: alocada? IAM? espaço livre %) | 8088 páginas (~ 64 MB) |
| **GAM** (Global Allocation Map) | 1 bit por extent (0 = alocado, 1 = livre) | 63904 extents (~ 4 GB) |
| **SGAM** (Shared GAM) | 1 bit por extent (1 = mixed extent com slots livres) | 63904 extents (~ 4 GB) |
| **IAM** (Index Allocation Map) | 1 página por allocation unit, cobre extents do objeto | Cresce com o objeto |
| **DCM** (Differential Changed Map) | 1 bit por extent (mudou desde último full backup) | 63904 extents |
| **BCM** (Bulk Changed Map) | 1 bit por extent (mudou em bulk operation) | 63904 extents |

**Por que isso importa diagnóstico:**

Quando o tempdb tem dezenas de queries criando temp tables simultâneas, todas precisam ler/escrever PFS, GAM, SGAM. Contenção em **páginas específicas** (2:1:1 = file 2 (tempdb), page 1 (PFS); 2:1:2 = GAM; 2:1:3 = SGAM) aparece como wait `PAGELATCH_UP` ou `PAGELATCH_EX`.

**Mitigação:**
- Múltiplos data files para tempdb (1 por scheduler, max 8 por padrão)
- Trace flag 1118 (auto em 2016+) e 1117 (auto growth simétrico, auto em 2016+)
- Memory-optimized tempdb metadata (2019+) para reduzir contenção em system tables

### 4.5 DBCC PAGE e DBCC IND

Comandos não documentados (mas amplamente usados na comunidade) para inspeção física:

```sql
-- Habilita output no SSMS
DBCC TRACEON(3604);

-- DBCC PAGE: lê uma página específica
-- Sintaxe: DBCC PAGE (database, file, page, print_option)
-- print_option: 0 (header only), 1 (header + linhas), 2 (header + bytes), 3 (header + linhas detalhadas)
DBCC PAGE ('WideWorldImporters', 1, 8, 3);

-- DBCC IND: lista todas as páginas de um objeto/índice
-- Sintaxe: DBCC IND (database, object, index_id)
-- index_id: -1 = todos, 0 = heap, 1 = clustered, 2+ = nonclustered
DBCC IND ('WideWorldImporters', 'Sales.Orders', 1);
```

Moderno: `sys.dm_db_database_page_allocations` retorna mesma info do DBCC IND como rowset (mais fácil de filtrar).

### 4.6 Allocation Units

Cada objeto pode ter até 3 allocation units por partição:

| Allocation unit | Conteúdo |
|---|---|
| IN_ROW_DATA | Linhas que cabem em 8060 bytes |
| LOB_DATA | Colunas LOB (VARCHAR(MAX), NVARCHAR(MAX), XML, etc.) > 8000 bytes |
| ROW_OVERFLOW_DATA | Variáveis (VARCHAR/NVARCHAR) que estouram 8060 mas não chegam a LOB |

`sys.allocation_units` mostra todos.

### 4.7 Tempdb: o ponto cego mais comum

Tempdb é compartilhado por TODAS as conexões para:
- Temp tables, table variables
- Sort/hash work tables
- Version store (RCSI, SNAPSHOT)
- Online index rebuild
- Cursors

Por isso é o file group mais sensível a contenção.

**Boas práticas modernas:**
- 1 data file por scheduler (até 8) — `sys.dm_os_schedulers` mostra schedulers visíveis
- Files do mesmo tamanho (auto growth simétrico)
- Em pré-2016: TF 1117 + 1118; em 2016+: implícito
- Considerar tempdb em SSD dedicado (latência baixa, IOPS altos)
- Memory-optimized tempdb metadata em 2019+ (`ALTER SERVER CONFIGURATION SET MEMORY_OPTIMIZED TEMPDB_METADATA = ON`)

### 4.8 Cenário de produção

**Cliente:** sistema de bilhetagem online, SQL Server 2017, 32 CPUs, 256 GB RAM.
**Sintoma:** durante picos (vendas de show), CPU em 60% mas latência de queries simples disparava de 50ms para 3s.
**Diagnóstico inicial:** wait stats top = `PAGELATCH_UP` em `2:1:1`. Tempdb PFS contention clássica.
**Investigação:** instância tinha apenas 1 data file no tempdb (10 GB). Schedulers visíveis = 32.
**Mitigação:**
1. Criar 7 data files adicionais (total 8), mesmo tamanho
2. TF 1117 + 1118 já implícitos por estar em 2017
3. Avaliar memory-optimized tempdb metadata (rejeitado por compat ainda em homologação)
**Resultado:** PAGELATCH_UP caiu de 65% do wait time para 3% nos picos seguintes.

### 4.9 Script `04-storage-pages-extents.sql`

Cobre:
- Listar páginas de uma tabela conhecida (sys.dm_db_database_page_allocations)
- DBCC PAGE em página de dados (modo 3)
- Investigar PFS contention (`sys.dm_os_wait_stats` + filtros tempdb)
- Tempdb file metrics (sys.master_files + sys.dm_io_virtual_file_stats)
- Identificar allocation units pesadas

### 4.10 Exercícios

1. Crie tabela `dbo.TestePage(id INT, fixo CHAR(2000))` e insira 10 linhas. Use DBCC IND + DBCC PAGE para ver fisicamente uma linha. Quantas linhas couberam por página? Faz sentido?
2. Mesma tabela, troque `CHAR(2000)` por `CHAR(4000)`. Quantas por página agora? Adicione coluna `VARCHAR(MAX)` com 9 KB de dados — em qual allocation unit foi parar?
3. Faça benchmark: simule contenção em tempdb com 50 conexões criando temp tables em loop. Meça PAGELATCH_UP antes e depois de criar mais data files.

---

## Capítulo 5 – Index Internals I: Heaps e B-tree

### 5.1 Heap (sem clustered index)

Tabela sem clustered index = heap. Linhas armazenadas em ordem arbitrária. Localização de uma linha = RID (Row Identifier: file:page:slot).

**IAM (Index Allocation Map)** mapeia todas as páginas alocadas para o heap.

**Forwarded records:** se você UPDATE uma linha de variable-length e ela não cabe mais na página, SQL Server move para outra página e deixa um "ponteiro" (forwarding pointer) na original. Resultado:
- Leitura: 1 I/O para chegar na página original + 1 I/O para seguir o ponteiro = duplica I/O
- Visível em `sys.dm_db_index_physical_stats` (forwarded_record_count)
- Mitigação: REBUILD do heap (`ALTER TABLE x REBUILD;`) ou criar clustered index

### 5.2 Estrutura B-tree

Clustered index (e nonclustered) usa estrutura **B-tree** (mais especificamente B+ tree, onde só folhas têm dados).

```
                     [Root Page]
                          │
              ┌───────────┼───────────┐
              │           │           │
        [Intermediate]  [Inter]   [Intermediate]
              │           │           │
       ┌──────┼──────┐   ...    ┌────┼────┐
   [Leaf]  [Leaf]  [Leaf]    [Leaf][Leaf][Leaf]
   (data) (data)  (data)    (data)(data)(data)
```

- **Root → Intermediate → Leaf**
- Leaf de clustered = data pages (linhas completas, ordenadas pela clustering key)
- Leaf de nonclustered = chave + included columns + clustering key (ou RID se heap)
- **Fan-out:** quantos filhos por página intermediária. Mais fan-out → árvore mais rasa → menos I/O para lookup. Determinado pelo tamanho da chave.

**Profundidade típica:** ~3-4 níveis para tabelas grandes. Lookup por chave em tabela de 1 bilhão de linhas = ~4 I/Os lógicos.

### 5.3 Clustered vs Nonclustered

| Aspecto | Clustered | Nonclustered |
|---|---|---|
| Quantidade por tabela | 1 (define ordem física) | Até 999 |
| Leaf contém | Linha completa | Chave + included + clustering key (ou RID) |
| Uso típico | Chave primária ou ordem frequente | Coberturas para queries específicas |
| Impacto em DML | Reorganiza dados em INSERT/UPDATE de chave | Mais barato em DML |

### 5.4 Page splits

Em B-tree, linhas precisam ficar **fisicamente ordenadas pela chave** (no clustered) ou pela chave do índice (nonclustered).

Quando você insere uma linha que não cabe na página apropriada, ou UPDATE uma linha de variable-length que cresce e não cabe:

1. SQL Server cria nova página
2. Move ~50% das linhas para a nova página
3. Atualiza pointers da página anterior/próxima
4. Atualiza páginas pais

**Custo:** O(1) em operações puras, mas:
- Cada split = ~4 I/Os (página original, nova, anterior, próxima)
- **Gera log proporcional à movimentação** — split de página cheia gera ~16 KB de log
- Fragmentação lógica: nova página pode estar fisicamente longe da original

**Good vs bad page splits:**
- **Good split:** ocorre no FINAL do índice (chave crescente como IDENTITY). Apenas cria nova página, sem mover linhas. Mínimo de log.
- **Bad split:** ocorre no MEIO (UPDATE de variable-length, insert com chave aleatória tipo GUID). Move 50% das linhas, gera log significativo.

### 5.5 Fillfactor

Quantos % da página são preenchidos no momento de INSERT/REBUILD/REORGANIZE inicial. Default = 100 (preencher totalmente).

| Fillfactor | Implicação |
|---|---|
| 100 | Mais densidade, menos páginas, menos I/O. Bom para read-only ou append-only. Page splits frequentes em UPDATE de variable-length. |
| 80 | 20% de espaço por página para crescer. Reduz page splits. Custo: 25% mais páginas = mais I/O. |
| 70 | Para índices com muita atividade de UPDATE em variable-length e GUID-keyed. |

**Regra prática:** fillfactor é trade-off entre I/O extra (leitura) e log/CPU extra (split). Diagnóstico vem de **measurar** page splits via `sys.dm_db_index_operational_stats` (leaf_allocation_count, leaf_page_merge_count).

Cargo cult: "fillfactor 80 sempre" — errado. Tabela `Sales.Invoices` clustered por IDENTITY tem fillfactor 100 ideal.

### 5.6 Fragmentação

Dois tipos:

| Tipo | DMV column | O que mede |
|---|---|---|
| Logical (external) | `avg_fragmentation_in_percent` | % de páginas leaf cuja next_page não é fisicamente próxima |
| Physical (internal) | `avg_page_space_used_in_percent` | Quanto cada página leaf está cheia (oposto de "espaço vazio") |

**Impacto:**
- Logical fragmentation > 30%: read-ahead fica menos efetivo (random reads em vez de sequential)
- Physical fragmentation < 80%: I/O extra para ler menos dados úteis por página

**Quando importa:**
- Em SSD/NVMe moderno, logical fragmentation tem **muito menos impacto** que em HDD spinning. Sequential vs random read em SSD diferem por fator ~3x, não ~100x.
- Em scans grandes (relatórios), ainda importa.
- Em lookups individuais (OLTP), praticamente irrelevante.

### 5.7 REBUILD vs REORGANIZE

| Operação | O que faz | Quando |
|---|---|---|
| `ALTER INDEX ... REBUILD` | Reconstrói o índice do zero. Atualiza estatísticas com FULLSCAN. | Fragmentação > 30%; pode ser ONLINE (Enterprise) |
| `ALTER INDEX ... REORGANIZE` | Move páginas fisicamente para ordenar. Não atualiza stats. Não bloqueia. | Fragmentação 5-30%; sempre online |

**Custos:**
- REBUILD ONLINE gera log similar ao tamanho do índice (potencial estouro de log file)
- REBUILD OFFLINE bloqueia, mas é mais rápido e gera menos log
- REORGANIZE pode ser cancelado a qualquer momento (cada movimentação é uma transação)

### 5.8 Cenário de produção

**Cliente:** financeiro, SQL Server 2019, 2 TB de dados, jobs noturnos de REBUILD.
**Sintoma:** rebuild de tabela `dbo.Transactions` (200 GB) deixava transação aberta por 4h, log file chegava a 300 GB.
**Diagnóstico:** REBUILD ONLINE em recovery model FULL, sem backups de log durante a janela. Log_reuse_wait_desc = `LOG_BACKUP`.
**Causa raiz:** falta de backup de log durante o rebuild + ONLINE gera log extra.
**Correção:**
1. Backup de log a cada 30min durante a janela de manutenção
2. Para índices < 50 GB: REBUILD OFFLINE (mais rápido, menos log)
3. Para índices > 50 GB: avaliar partitioning para rebuild por partição
**Resultado:** log file estabilizou em 80 GB; janela caiu de 4h para 1h40.

### 5.9 Script `05-index-btree-heap.sql`

Cobre:
- `sys.dm_db_index_physical_stats` em 3 modos (LIMITED, SAMPLED, DETAILED)
- Identificar heaps com forwarded records
- Calcular fragmentação por tabela
- Detectar page splits via `sys.dm_db_index_operational_stats` (counters: leaf_allocation_count, leaf_page_merge_count)
- Demonstração de split: UPDATE em coluna VARCHAR que cresce

### 5.10 Exercícios

1. No lab, identifique se a tabela `Sales.OrderLines` tem clustered index. Se sim, qual é a chave? Sua estimativa: é uma chave crescente (good splits) ou aleatória (bad splits)?
2. Crie heap `dbo.HeapTest` com VARCHAR(200). Insira 1000 linhas com VARCHAR de 50 chars. UPDATE para VARCHAR de 200 chars. Veja `forwarded_record_count` antes e depois.
3. Para seu ambiente: rode `sys.dm_db_index_operational_stats` por uma hora. Liste top 5 tabelas com mais `leaf_allocation_count` (page splits). Estime fillfactor adequado para cada.

---

## Capítulo 6 – Index Internals II: Columnstore + In-Memory OLTP

### 6.1 Columnstore — por que existe

B-tree rowstore é ótimo para OLTP (lookups, ranges pequenos), péssimo para analytics (agregação em milhões de linhas). Em 2012, Microsoft introduziu **columnstore index** — armazenamento column-oriented com compressão pesada e batch mode processing.

**Compressão típica:** 5-10x em relação a rowstore PAGE compression. Tabela de 1 TB pode caber em 100 GB columnstore.

### 6.2 Estrutura física

```
Columnstore Index
   │
   ├─ Row Group 1 (até ~1M rows)
   │     ├─ Segment col_A (comprimido)
   │     ├─ Segment col_B (comprimido)
   │     └─ Segment col_C (comprimido)
   │
   ├─ Row Group 2 ...
   │
   ├─ Delta Store (OPEN) — rowstore B-tree pequeno
   │     ↓ (quando atinge ~1M rows)
   ├─ Delta Store (CLOSED) — pronto para compressão
   │     ↓ (tuple mover comprime)
   └─ Dictionary global (para encoding de strings)
```

**Row group:** até ~1.048.576 linhas. Comprimido em segments (1 por coluna). Estado: COMPRESSED, OPEN, CLOSED, TOMBSTONE.

**Delta store:** B-tree rowstore para INSERTs novos. Quando atinge limite (~1M linhas), fecha e tuple mover comprime para row group.

**Importante:** UPDATE não é eficiente em columnstore. Internamente: DELETE (marca em deleted bitmap) + INSERT no delta store. Operações batch pesadas degradam estrutura — requer rebuild/reorganize.

### 6.3 Clustered vs Nonclustered columnstore

| Tipo | Uso típico | Permite outros índices? |
|---|---|---|
| **Clustered Columnstore Index (CCI)** | Data warehouse. Tabela toda em formato columnstore. | Sim, NC rowstore em 2016+. Não suporta primary key (pode adicionar UNIQUE constraint via NC). |
| **Nonclustered Columnstore Index (NCCI)** | OLTP com agregações ocasionais (operational analytics). | Sim, base é rowstore. Pode ser filtrado em 2016+. |

### 6.4 Batch mode

Quando query usa columnstore (ou rowstore com batch mode habilitado em 2019+), o executor processa em batches de ~900 linhas em vez de uma a uma. Reduz overhead de CPU drasticamente.

**Demo:** mesma agregação em rowstore vs columnstore pode ser 100x mais rápida não por causa do I/O, mas pela redução de CPU em batch mode.

### 6.5 In-Memory OLTP (Hekaton)

Introduzido em 2014 para resolver gargalo específico: contenção de latch em hot tables com altíssima taxa de transação (queue tables, session state, IoT ingestion).

**Características fundamentais:**
- Tabelas em memória (durabilidade configurável: SCHEMA_AND_DATA ou SCHEMA_ONLY)
- **Sem locks. Sem latches.** Concorrência via MVCC (multi-version concurrency control) interno
- Linhas têm timestamps de início/fim; readers leem versão consistente sem bloquear writers
- Índices: HASH (lookups O(1)) ou RANGE (B-tree em memória)
- **Natively compiled procedures:** DLL gerada, executada em modo nativo (não interpretada). Restrições severas (sem cursor, sem dynamic SQL, sem CASE em ORDER BY, etc.)

### 6.6 Quando usar Hekaton

Quando NÃO usar (90% dos casos):
- Tabelas comuns com contenção moderada
- Workloads mistos (OLTP + analytics)
- Apps que não toleram restrições de DDL/DML

Quando USAR:
- Tabelas com >50% do wait time em PAGELATCH_EX/UP em páginas específicas
- Workloads de ingestion massiva (IoT, telemetria, logs)
- Session state em escala
- Queue tables (com leituras destrutivas)

### 6.7 Cenário de produção

**Cliente:** plataforma de IoT, 100k mensagens/segundo entrando em SQL Server 2019.
**Sintoma:** wait `PAGELATCH_EX` em hot tail pages da tabela `dbo.MessageQueue` ≈ 80% do wait time.
**Análise:** clustered index com chave IDENTITY = todas as inserts iam para a mesma página final, latch contention.
**Opções avaliadas:**
1. Particionar por hash — adicionaria complexidade de manutenção
2. Reverse the clustered key (chave aleatória) — bad page splits, fragmentação
3. **Hekaton SCHEMA_AND_DATA** — sem latches, sem locks
**Implementação:** memory-optimized table com hash index na chave; natively compiled proc para INSERT.
**Resultado:** throughput dobrou (200k msg/s), latência caiu 70%. Custo: 4 GB de RAM extra dedicada.

### 6.8 Script `06-index-columnstore-hekaton.sql`

Cobre:
- Criar nonclustered columnstore em tabela WWI grande
- Comparar plano rowstore vs columnstore (mesma agregação)
- Inspecionar row groups (`sys.column_store_row_groups`)
- Detectar row groups subótimos (< 100k rows ou estados OPEN antigos)
- Demo Hekaton: criar memory-optimized table, comparar com tabela tradicional sob carga

### 6.9 Exercícios

1. Crie NCCI em `Sales.OrderLines`. Rode `SELECT StockItemID, SUM(Quantity) FROM Sales.OrderLines GROUP BY StockItemID` antes e depois. Compare CPU + I/O + tempo via STATISTICS IO/TIME.
2. Inspecione row groups da NCCI. Quantos rows por row group? Algum em estado OPEN ou CLOSED há tempo (problema potencial)?
3. Liste 3 tabelas no seu ambiente onde NCCI seria útil. Justifique. Liste 1 onde seria contra-indicado.

---

## Capítulo 7 – Transaction Log e Recovery

### 7.1 WAL — Write-Ahead Logging

Invariante absoluta do SQL Server: **toda modificação de página é registrada no log ANTES de ser escrita na página de dados**.

Por quê: durabilidade ACID. Em caso de crash, o log permite reconstruir o estado consistente.

Implicação: log file é o gargalo de write de qualquer carga OLTP. Latência baixa no log = throughput alto. Storage do log deve ter **latência < 5ms** sustentada.

### 7.2 VLF (Virtual Log Files)

O log file físico (`.ldf`) é dividido internamente em **VLFs**. SQL Server escreve sequencialmente; quando chega no fim, reusa do início (se o segmento foi truncado).

```
.ldf file
┌──────┬──────┬──────┬──────┬──────┬──────┐
│ VLF1 │ VLF2 │ VLF3 │ VLF4 │ VLF5 │ VLF6 │
└──────┴──────┴──────┴──────┴──────┴──────┘
   ↑              ↑                       ↑
  (active)    (current write)         (inactive, reusable)
```

**Estados:**
- ACTIVE: contém transações não persistidas
- RECOVERY: necessário para crash recovery
- INACTIVE: pode ser truncado/reusado

**Tamanho do VLF: determinado pelo autogrowth do log:**

| Autogrowth | VLFs criados |
|---|---|
| < 64 MB | 4 VLFs |
| 64 MB – 1 GB | 8 VLFs |
| > 1 GB | 16 VLFs |

**Problema clássico:** log file que cresceu 1000 vezes de 10 MB = 4000 VLFs minúsculos. Recovery fica lentíssimo (cada VLF é varrido).

**Boas práticas:**
- Pré-aloque o log no tamanho final esperado
- Autogrowth em incremento grande (1-4 GB), não em MB
- Mantenha < 50 VLFs para logs de até 64 GB
- Em 2017+: `sys.dm_db_log_info` mostra VLFs com colunas modernas (antes só DBCC LOGINFO)

### 7.3 LSN — Log Sequence Number

Cada record no log tem um LSN: triplet `<VLF:logblock:slot>`. LSNs são monotonamente crescentes (ordem absoluta).

LSN é fundamental para:
- Recovery (analysis phase identifica último checkpoint LSN, redo a partir dali)
- Backup chain (cada backup tem first_lsn e last_lsn — devem encaixar)
- Replication / CDC / Always On AG (rastreia o que foi enviado)

### 7.4 Recovery Models

| Model | Log truncation | Permite point-in-time? | Uso |
|---|---|---|---|
| SIMPLE | Automática no checkpoint | Não (só backup full/diff) | Dev, DW estático, dados recuperáveis |
| FULL | Apenas via backup de log | Sim | Maioria das produções |
| BULK_LOGGED | Apenas via backup de log; bulk ops minimally-logged | Sim, mas não no intervalo de bulk op | Janela de carga em DW |

**Implicações práticas:**
- SIMPLE: log nunca cresce indefinidamente, mas perde tudo entre full backups
- FULL: log cresce até o próximo backup de log; sem backup = log file estoura
- BULK_LOGGED: bulk insert / select into / index rebuild geram log mínimo (apenas allocations), reduzindo I/O do log durante essas operações

### 7.5 Checkpoints

O checkpoint **persiste dirty pages em disco** e marca um ponto no log a partir do qual recovery pode começar.

**Tipos:**
- **Automatic checkpoint:** baseado em `recovery interval` (default = 0 = SQL escolhe; tipicamente ~1min)
- **Indirect checkpoint:** baseado em `target_recovery_time_seconds` (default 60s em 2016+; 0 em 2014-). Spreads writes ao longo do tempo, evita "checkpoint storm"
- **Manual checkpoint:** `CHECKPOINT [duration]`
- **Internal checkpoint:** ALTER DATABASE, backup, shutdown

**Por que indirect é melhor:** automatic acumula dirty pages até disparar e então faz I/O em rajada. Indirect distribui ao longo do tempo (mais previsível, menor pico).

### 7.6 Crash recovery — as 3 fases

Quando SQL Server inicia após crash, cada database passa por:

1. **Analysis:** lê log do último checkpoint até o fim. Identifica transações ativas no momento do crash e dirty pages não persistidas.
2. **Redo (roll forward):** reaplica todas as modificações registradas no log para todas as dirty pages identificadas. Coloca o database no estado em que estava no momento do crash.
3. **Undo (rollback):** desfaz transações que estavam ativas mas não commitadas. Após essa fase, database está consistente.

Em Enterprise edition: durante o **redo**, database pode ficar acessível (fast recovery — 2005+). Durante undo, queries em linhas não-undonas podem rodar (Accelerated Database Recovery em 2019+).

### 7.7 log_reuse_wait_desc

Quando o log não pode ser truncado, esta coluna em `sys.databases` diz por quê:

| Valor | Significado | Mitigação |
|---|---|---|
| NOTHING | Pode truncar (estado normal momentâneo) | — |
| CHECKPOINT | Aguardando checkpoint | Espere ou force CHECKPOINT |
| LOG_BACKUP | (FULL/BULK_LOGGED) precisa de backup de log | Faça backup de log |
| ACTIVE_BACKUP_OR_RESTORE | Backup/restore em andamento | Espere terminar |
| ACTIVE_TRANSACTION | Transação aberta há tempo | Identifique via DBCC OPENTRAN, mate se preciso |
| DATABASE_MIRRORING | Mirror lento | Verifique latência do mirror |
| REPLICATION | Subscriber lento | Verifique distributor |
| DATABASE_SNAPSHOT | Snapshot ativo | Drop snapshot |
| LOG_SCAN | DBCC LOG / CDC reader | Espere ou drop CDC |
| AVAILABILITY_REPLICA | AG secondary atrasado | Verifique latência do AG |
| OLDEST_PAGE | Indirect checkpoint mantendo página suja antiga | Aumente target_recovery_time ou rode CHECKPOINT |
| XTP_CHECKPOINT | In-memory OLTP checkpoint | Avalie configuração XTP |

### 7.8 Cenário de produção

**Cliente:** ERP, sex 23h sábado, alerta: log file de `prod_erp.ldf` em 95%.
**Pergunta direta:** `SELECT name, log_reuse_wait_desc FROM sys.databases WHERE name = 'prod_erp';`
**Resposta:** `ACTIVE_TRANSACTION`.
**DBCC OPENTRAN:** transação aberta por session 87, iniciada há 4 horas, em pending state.
**Investigação session 87:** chamada de uma stored procedure de relatório que abriu `BEGIN TRAN`, fez SELECTs longos, e desconectou sem COMMIT/ROLLBACK (provavelmente travamento de cliente sem timeout).
**Mitigação imediata:** KILL 87 (rollback automático, ~2min).
**Mitigação estrutural:** revisar a stored procedure (transação desnecessária para SELECTs); configurar timeout no app; alertar sobre transações abertas > 10min.

### 7.9 Script `07-log-recovery.sql`

Cobre:
- `sys.dm_db_log_info` (VLFs do database atual)
- `sys.dm_db_log_space_usage` (espaço usado/livre)
- Identificar log_reuse_wait_desc de todos os DBs
- DBCC OPENTRAN
- Simulação: induzir VLF fragmentation e mostrar via dm_db_log_info

### 7.10 Exercícios

1. Para cada database em sua produção, liste log_reuse_wait_desc. Para os que não estão em NOTHING, justifique tecnicamente.
2. Em WideWorldImporters, conte VLFs. Se for "muitos" (>100), reduza o log e recrie no tamanho final. Compare via `sys.dm_db_log_info`.
3. Simule transação aberta longa: BEGIN TRAN + UPDATE em 1 linha, deixe aberta. Veja log_reuse_wait_desc, DBCC OPENTRAN. ROLLBACK e veja voltar ao normal.

---

## Capítulo 8 – Locking e Latching

### 8.1 Locks ≠ Latches (a distinção crítica)

| | Lock | Latch |
|---|---|---|
| Protege | Consistência lógica (linhas, chaves, partições) | Estrutura física em memória (página, B-tree node) |
| Duração | Transação inteira (ou até statement, se isolation menor) | Microssegundos (operação física) |
| Granularidade | RID/KEY/PAGE/OBJECT/DATABASE | Página específica |
| Visibilidade | `sys.dm_tran_locks` | `sys.dm_os_latch_stats`, `sys.dm_os_waiting_tasks` |
| Sob controle | Isolation level | Não controlável diretamente |
| Conflito gera | Blocking (Wait com `LCK_M_*`) | Wait com `PAGELATCH_*` |

Confundir os dois é um dos erros mais comuns no diagnóstico.

### 8.2 Modos de lock

| Modo | Símbolo | Compatível com |
|---|---|---|
| Shared | S | S, IS, U (parcial) |
| Exclusive | X | nenhum |
| Update | U | S, IS |
| Intent Shared | IS | IS, IX, SIX, S |
| Intent Exclusive | IX | IS, IX |
| Shared with Intent Exclusive | SIX | IS |
| Schema Stability | Sch-S | Sch-S |
| Schema Modification | Sch-M | nenhum |
| Bulk Update | BU | BU |
| Key-range (RangeS_S, RangeS_U, RangeI_N, RangeX_X) | Range* | (matriz própria) |

**Hierarquia de intent:** quando você toma X em uma linha, automaticamente toma IX na página e IX na tabela. Isso evita que outra transação tome S na tabela e crie inconsistência.

### 8.3 Granularidade e escalation

Locks tomados em ordem crescente de granularidade:

```
DATABASE
   └─ TABLE (OBJECT)
        └─ PAGE
             └─ KEY / RID
```

**Lock escalation:** se uma transação acumula ≥ 5000 locks em um único objeto, SQL Server escala para um lock no objeto inteiro (LCK_M_X em OBJECT). Trade-off:
- Vantagem: economiza memória (cada lock ~96 bytes; 5000 = 480 KB)
- Desvantagem: bloqueia outras transações que tocariam linhas diferentes

Escalation também pode ser disparada por pressão de memória (lock memory > 40% do disponível).

**Mitigação:**
- `ALTER TABLE x SET (LOCK_ESCALATION = DISABLE)` (cuidado: pode esgotar lock memory)
- Quebrar batch grandes em lotes < 5000 linhas
- Ler em chunks para relatórios

### 8.4 Tipos de latch

| Tipo | Quando |
|---|---|
| PAGELATCH | Página já em buffer pool (em RAM) — operação física |
| PAGEIOLATCH | Página sendo trazida do disco (I/O ativo) |
| LATCH | Estrutura interna (não-página): hash table, lista de schedulers, etc. |
| TRAN_MARKLATCH | Marcação de transação |

**PAGEIOLATCH como gargalo:** indica I/O lento (storage). Se total > 20% dos waits, problema é disco.
**PAGELATCH como gargalo:** indica contenção de páginas em memória. Em tempdb (allocation pages: PFS, GAM, SGAM), muito comum.

### 8.5 Blocking chains

Quando session A tem lock que session B precisa, B fica em wait `LCK_M_*`. Se C precisa de algo que B tem, C também espera. Esta é uma **chain**.

`sys.dm_exec_requests` mostra `blocking_session_id`. Recursão simples mapeia a chain.

**Cabeça da chain:** sessão sem blocker (blocking_session_id = 0). É a verdadeira causa.

Padrão diagnóstico:
1. Identificar sessão cabeça
2. Ver `sys.dm_exec_sql_text(handle)` para descobrir o que ela está fazendo
3. Decidir: esperar, KILL, ou consertar a query

### 8.6 Deadlocks

Dois (ou mais) processos esperando recursos um do outro. SQL Server detecta em ~5 segundos via `lock monitor thread` e escolhe **vítima** (a transação com menor `DEADLOCK_PRIORITY` ou menor custo de rollback) para abortar com erro 1205.

**Captura moderna:** xevent `system_health` (sempre ativa em 2008+) registra deadlocks com graph XML. Não precisa configurar trace.

**Anatomia de um deadlock graph:**
- Processos envolvidos (SPID, isolation, app, hostname)
- Recursos envolvidos (page, key, object)
- Quem segura o quê + quem espera o quê

**Padrões comuns:**
- **Bookmark lookup deadlock:** session A tem X na chave do índice clustered, espera S no nonclustered; B tem S no nonclustered (planning lookup), quer X no clustered (update). Mitigação: covering index ou OUTPUT na proc.
- **Convoy deadlock:** múltiplas sessões alterando linhas em ordens diferentes. Mitigação: padronizar ordem de acesso em apps.
- **Lock escalation deadlock:** batch grande escala para object lock, outra sessão pequena já tem S em linha. Mitigação: quebrar batch.

### 8.7 Spinlocks

Estruturas internas curtíssimas que protegem dados extremamente quentes (ex: lock manager hash table). Implementadas como busy-wait (CPU loop) — não cedem CPU.

Em workloads normais, invisíveis. Em workloads extremos (>50k transações/s), spinlock contention pode aparecer:
- `sys.dm_os_spinlock_stats` mostra `spins`, `collisions`, `backoffs`
- Ratio collisions/spins > 0.01% sustentado = investigar
- Mitigação: trace flags específicos (ex: 1118 historicamente para LOCK_HASH), upgrade de versão (engineering frequentemente otimiza spinlocks problemáticos), reduzir paralelismo

Para 99% dos DBAs: spinlocks são curiosidade. Mencionado para você saber que existem.

### 8.8 Cenário de produção

**Cliente:** logística, SQL Server 2017, sistema de roteirização.
**Sintoma:** deadlocks recorrentes (~30/dia) entre 2 stored procedures: `dbo.AtualizaRota` e `dbo.RecalculaCustos`.
**Captura:** xevent system_health, query no `target_data` para extrair os XMLs.
**Anatomia do deadlock graph:**
- `AtualizaRota` tomava X em `Rotas` (linha), depois X em `Custos` (mesma chave de rota)
- `RecalculaCustos` tomava X em `Custos`, depois X em `Rotas`
- Padrão: **ordens de acesso opostas**
**Correção:**
1. Padronizar: ambas as procs sempre acessam Rotas primeiro, Custos depois
2. Reduzir transações longas (cada proc tinha BEGIN TRAN cobrindo 5+ statements; foi reescrito para usar transações mais curtas)
**Resultado:** deadlocks zerados em 48h.

### 8.9 Script `08-locking-latches.sql`

Cobre:
- Active locks (sys.dm_tran_locks)
- Blocking chains com recursão (CTE)
- Reader do xevent system_health para deadlock graphs
- Top latches (sys.dm_os_latch_stats)
- Spinlocks (sys.dm_os_spinlock_stats)
- Identificar lock escalation events

### 8.10 Exercícios

1. Identifique no system_health do seu ambiente: quantos deadlocks nos últimos 7 dias? Liste os 3 mais frequentes por padrão (par de procs/queries).
2. Simule blocking: sessão A faz `BEGIN TRAN; UPDATE Sales.Customers SET DeliveryRun = 'X' WHERE CustomerID = 1;` (não COMMIT). Sessão B faz SELECT da mesma linha. Sessão C tenta UPDATE em outra linha da mesma página. Mapeie a chain.
3. Force lock escalation: BEGIN TRAN; DELETE de 10000 linhas em tabela. Veja em `sys.dm_tran_locks` que o lock subiu para OBJECT. ROLLBACK.

---

## Capítulo 9 – Isolation Levels e Versioning

### 9.1 As 4 anomalias clássicas (ANSI)

| Anomalia | Definição |
|---|---|
| Dirty read | Ler dado de transação não-commitada (que pode dar rollback) |
| Non-repeatable read | Mesma query em momentos diferentes da transação retorna dados diferentes (alguém UPDATE/DELETE entre) |
| Phantom read | Mesma query retorna mais/menos linhas (alguém INSERT entre) |
| Write skew | Duas transações leem mesmas linhas, decidem updates baseados nelas, ambas comitam (concorrência otimista mal-aplicada) |

### 9.2 Os 4 níveis ANSI

| Nível | Previne | Não previne |
|---|---|---|
| READ UNCOMMITTED | — | dirty, non-repeatable, phantom, write skew |
| READ COMMITTED (default) | dirty | non-repeatable, phantom, write skew |
| REPEATABLE READ | dirty, non-repeatable | phantom, write skew |
| SERIALIZABLE | tudo | — (mas custa caro) |

### 9.3 Implementação pessimista (locks)

Em SQL Server default:
- **READ COMMITTED:** S locks tomados durante o read, liberados imediatamente após
- **REPEATABLE READ:** S locks mantidos até o fim da transação (impede UPDATE/DELETE)
- **SERIALIZABLE:** RANGE locks (key-range) cobrem intervalos, impedindo INSERTs no meio

Trade-off: mais isolamento = mais blocking.

### 9.4 NOLOCK = READ UNCOMMITTED

`SELECT ... FROM x WITH (NOLOCK)` equivale a `SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED`. Não toma S locks (não bloqueia, não é bloqueado).

**Mitos:**

> "NOLOCK é mais rápido"

Marginalmente, e às custas de:
- **Dirty reads:** podem ler linha em meio a UPDATE que vai rollback
- **Missing rows:** durante scan, se uma página split, linhas podem **sumir** do resultado
- **Duplicate rows:** mesma página split pode fazer linha aparecer **duas vezes**

`NOLOCK` em relatórios financeiros = bug latente esperando hora.

### 9.5 Versioning — RCSI e SNAPSHOT

A partir de 2005, SQL Server suporta **versioning** (MVCC) para resolver conflito de leitura/escrita sem locks.

#### Read Committed Snapshot Isolation (RCSI)

```sql
ALTER DATABASE x SET READ_COMMITTED_SNAPSHOT ON;
```

Substitui o RC default. Comportamento novo:
- SELECTs lêem **snapshot do momento do início do statement** (não da transação)
- Não toma S locks; não bloqueia writers
- Sempre vê dados commitados (não dirty)

**Implementação:** version store em tempdb. Cada UPDATE/DELETE em tabela com RCSI gera uma versão antiga em tempdb, com timestamp. Readers leem a versão apropriada.

**Custo:** tempdb crescimento, +14 bytes por linha modificada (header de versão).

#### SNAPSHOT Isolation

```sql
ALTER DATABASE x SET ALLOW_SNAPSHOT_ISOLATION ON;
-- em sessão:
SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
```

Snapshot do início da **transação** (não do statement). Toda a transação vê estado consistente do começo.

**Risco específico: write skew.** Duas transações em SNAPSHOT podem ler dados, decidir updates independentes, e ambas comitarem com inconsistência lógica (ex: duas transferências que esgotam o saldo cada uma achando que tinha saldo).

**Mitigação:** `UPDATE conflict` em SNAPSHOT — SQL Server detecta se a linha foi modificada entre a leitura e o UPDATE, e aborta com erro 3960.

### 9.6 Version store

Em tempdb, estrutura interna que armazena versões antigas:
- `sys.dm_tran_version_store` (linha por linha — pesado)
- `sys.dm_tran_version_store_space_usage` (totais — leve)
- `sys.dm_tran_active_snapshot_database_transactions` (transações ativas mantendo versões)

**Dimensionamento:** version store cresce com:
- Taxa de write em tabelas RCSI/SNAPSHOT
- Duração das transações de leitura mais longas (transação aberta = versões não podem ser limpas)

**Sintoma de problema:**
- `SE` no log do SQL Server: "Version store full"
- tempdb crescendo sem motivo aparente
- Wait `SQLTRACE_FILE_BUFFER` ou waits em tempdb

### 9.7 Quando usar cada um

| Carga | Sugestão |
|---|---|
| OLTP padrão | **RCSI** (substitui RC; melhor concorrência) |
| Relatório em tempo real, consistência por transação | **SNAPSHOT** com handling de UPDATE conflicts |
| Auditoria, regulatório (precisa de consistência absoluta) | **SERIALIZABLE** |
| Read-only DW | **READ UNCOMMITTED** ou snapshot dedicado |

**NOLOCK específico:** evite. Se precisar de não-bloqueio, RCSI ou SNAPSHOT entregam isso com correctness.

### 9.8 Cenário de produção

**Cliente:** plataforma de e-commerce migrou de RC para RCSI. Após 48h, tempdb cresceu de 50 GB para 800 GB.
**Diagnóstico:**
- `sys.dm_tran_version_store_space_usage`: 700+ GB no version store
- `sys.dm_tran_active_snapshot_database_transactions`: 1 transação ativa há 14 horas (!)
**Raiz:** job de relatório legado abria `BEGIN TRAN`, fazia 30+ SELECTs em loops, e às vezes não fechava (cliente desconectava). Cada hora, mais versões ficavam "presas" sem poder ser limpas (porque a transação aberta poderia ainda precisar delas).
**Correção:**
1. KILL da transação fantasma → version store caiu para 80 GB em 10min
2. Refatorar job: cada SELECT em sua própria conexão, sem BEGIN TRAN
3. Adicionar alerta: transações abertas > 30min em DBs com RCSI

### 9.9 Script `09-isolation-rcsi-snapshot.sql`

Cobre:
- Verificar isolation level da sessão atual
- Estado de RCSI/SNAPSHOT por database
- Tamanho do version store
- Demo: 2 sessões em RCSI vs RC default (mostrar diferença de bloqueio)
- Demo: write skew em SNAPSHOT (2 sessões transferindo saldo)

### 9.10 Exercícios

1. Para cada database de produção, identifique se RCSI/SNAPSHOT estão ON. Justifique a escolha (ou questione).
2. Simule write skew: em SNAPSHOT, 2 sessões transferindo de conta A (R$ 100) — cada uma tira R$ 60. Comprove que ambas comitam e o saldo fica negativo.
3. Para um job de relatório no seu ambiente, identifique a duração média da transação. Se > 1min e RCSI ON, calcule impacto potencial em tempdb.

---

## Capítulo 10 – Query Processing Pipeline

### 10.1 As 4 fases

```
SQL chega
    ↓
┌──────────────┐
│ 1. Parse     │  Verifica sintaxe. Output: parse tree.
└──────────────┘
    ↓
┌──────────────┐
│ 2. Algebrize │  Resolve nomes (tabelas, colunas), valida tipos,
│              │  agrega binding. Output: query tree.
└──────────────┘
    ↓
┌──────────────┐
│ 3. Optimize  │  Cost-based optimizer. Aplica transformações.
│              │  Escolhe plano. Output: execution plan.
└──────────────┘
    ↓
┌──────────────┐
│ 4. Execute   │  Roda o plano. Retorna resultset.
└──────────────┘
```

Plan cache evita repetir 1-3 se o mesmo SQL (literal) já foi processado. Statement-level cache em SQL Server 2008+.

### 10.2 Optimizer — cost-based

Não busca o plano ótimo (NP-hard). Busca **um plano bom o suficiente em tempo razoável**.

**Search phases:**
- **Phase 0 (transaction processing):** queries triviais (1 tabela, sem joins complexos). Plano em milissegundos.
- **Phase 1 (quick plan):** maioria das queries OLTP.
- **Phase 2 (full optimization):** queries complexas com muitos joins.

**Cost-based:** cada operador (Scan, Seek, Sort, Hash, Merge, Loop join) tem custo estimado em "cost units" (uma combinação de I/O + CPU). Optimizer escolhe combinação de menor custo total.

**Transformation rules:** > 400 regras que reescrevem partes da árvore (ex: predicate push-down, join reorder, subquery unnesting).

### 10.3 Estatísticas

Optimizer precisa estimar quantas linhas cada operador vai produzir (**cardinalidade**). Para isso, usa estatísticas por coluna/índice.

**Estrutura de uma estatística:**
- **Histogram:** distribuição de valores em até 200 buckets (steps). Cada step tem range, distinct count, total count.
- **Density vector:** densidade média (= 1 / distinct values)
- **String summary:** trigrams para LIKE 'x%'

**Sampling:**
- Default: sample baseado em tamanho da tabela (% decrescente com tabelas maiores)
- `FULLSCAN`: 100% das linhas (caro, mas precisão máxima)
- `SAMPLE N PERCENT`: customizado

**Auto-update:**
- Tabelas pequenas (<500 rows): 500 modificações + 20%
- Tabelas grandes (>500 rows): em SQL 2014-: 500 + 20%; em SQL 2016+: `sqrt(1000 * cardinalidade)` (muito menor → updates mais frequentes)

**Sinal de stats velhas:** Estimated rows muito diferente de Actual rows em alguns operadores.

### 10.4 Cardinality Estimator (CE)

Componente do optimizer que calcula cardinalidades.

| CE | Versão | Notas |
|---|---|---|
| Legacy CE (70) | SQL Server pré-2014 | Conservador, assumia independência |
| New CE (120) | 2014 | Reescrito; melhor para queries modernas, regressões em queries legacy |
| CE 130-160 | 2016-2022 | Ajustes incrementais |
| CE 170-200 | 2025 | Melhorias em estimativas para joins complexos e DISTINCT |

**Compatibility level** controla qual CE é usado: `ALTER DATABASE x SET COMPATIBILITY_LEVEL = 130` força CE 130.

**Hints específicos:**
- `OPTION (USE HINT('FORCE_LEGACY_CARDINALITY_ESTIMATION'))` — força CE 70
- `OPTION (USE HINT('QUERY_OPTIMIZER_HOTFIXES'))` — habilita correções do optimizer disponíveis
- Database-scoped option: `LEGACY_CARDINALITY_ESTIMATION = ON`

### 10.5 Plan cache e recompile triggers

Por que um plano sai do cache (ou é recompilado):

| Trigger | Quando |
|---|---|
| Schema change | ALTER TABLE, novo índice, etc. |
| Statistics update | Auto ou manual em coluna usada |
| Explicit | `sp_recompile`, `WITH RECOMPILE`, `OPTION (RECOMPILE)` |
| Memory pressure | Plan cache shrink |
| Server restart | Cache esvaziado |
| Trace flag 4136 (e variantes) | Forçar recompiles específicos |

**Side effect indesejado:** UPDATE STATISTICS pode causar **recompile em massa** de procs cujos planos dependem da stat. Em produções grandes, isso é potencialmente caro — schedule UPDATE STATISTICS fora de horário de pico.

### 10.6 Estimated vs Actual — o sinal mais útil

Em qualquer plano de execução, cada operador tem **Estimated Rows** e (em actual plan) **Actual Rows**.

| Discrepância | Indica |
|---|---|
| Actual >> Estimated | Stats velhas, parameter sniffing, problema de CE em join |
| Estimated >> Actual | Filtro com baixa seletividade prevista; possível missing index |
| Casamento exato | Bom — optimizer está bem-informado |

Diferença > 10x em qualquer operador downstream merece investigação.

### 10.7 Parameter sniffing

Quando uma stored procedure é executada pela primeira vez, o optimizer compila o plano **otimizado para os parâmetros daquela execução**. Esse plano fica no cache e é reusado.

**Problema:** parâmetro X gera plano ótimo para X. Quando vem parâmetro Y (distribuição muito diferente), o plano "para X" é ruim para Y.

Exemplo clássico: filtro por `Country = 'BR'` (90% dos clientes) → optimizer usa scan. Cache esse plano. Nova chamada com `Country = 'JP'` (0.1% dos clientes) → usa scan quando deveria usar seek.

**Mitigações:**

| Técnica | Trade-off |
|---|---|
| `OPTION (RECOMPILE)` | Plano novo a cada execução. Custo de compilação. |
| `OPTION (OPTIMIZE FOR (@x = 'BR'))` | Força otimização para valor específico. |
| `OPTION (OPTIMIZE FOR UNKNOWN)` | Usa density vector (estimativa média). Plano "razoável para tudo". |
| Sub-procs | Quebra em procs com cargas similares. |
| **Parameter Sensitive Plan optimization** (2022+) | SQL Server mantém múltiplos planos por proc baseado em parâmetro. Auto. |

### 10.8 Cenário de produção

**Cliente:** sistema de cobrança, deploy de nova feature.
**Sintoma:** após deploy, proc `dbo.ConsultaInadimplentes` que antes rodava em 200ms passou a rodar em 30s. Intermitente.
**Investigação:**
1. Plano cacheado mostrado por `sys.dm_exec_query_plan` — index scan com Actual Rows 50M / Estimated Rows 200
2. Identificar a chamada que cacheou: filtro por status 'A' (ativo, raro). Optimizer escolheu seek + lookup, esperando 200 linhas
3. Chamada que aciona o lento: filtro por status 'X' (cancelado, comum: 50M linhas). Mesmo plano (seek + 50M lookups) = catastrófico
**Mitigação imediata:** `OPTION (RECOMPILE)` na proc
**Mitigação estrutural:**
- Database COMPAT_LEVEL = 160 (já estava): Parameter Sensitive Plan habilitado
- Criar índice cobrindo (`status, ... INCLUDE (...)`) que serve ambos os planos
- Adicionar OPTION (OPTIMIZE FOR UNKNOWN) como cinto + suspensório

### 10.9 Script `10-query-pipeline.sql`

Cobre:
- Top queries por total_worker_time (CPU acumulada)
- Plan cache size por tipo
- Identificar planos com discrepância Estimated vs Actual
- DBCC SHOW_STATISTICS em índice conhecido
- Demo de parameter sniffing controlado

### 10.10 Exercícios

1. No seu ambiente, identifique top 10 queries por total_worker_time. Para cada uma, capture o plano e identifique se há discrepância >10x em algum operador.
2. Para sua maior tabela: rode `DBCC SHOW_STATISTICS` em cada índice. Quando foi a última atualização? O histograma tem distribuição uniforme ou skewed?
3. Identifique 1 stored procedure no seu ambiente que sofre parameter sniffing. Aplique uma das mitigações e meça antes/depois.

---

## Encerramento

### O que você levou

Se chegou até aqui consumindo apostila + scripts + exercícios, você consegue:

1. **Ler wait stats** entendendo o que cada wait significa em termos do motor (não decorando lista)
2. **Diagnosticar CPU pressure** distinguindo carga real de contenção via signal_wait
3. **Interpretar memory clerks** e identificar root cause de RESOURCE_SEMAPHORE
4. **Inspecionar páginas** via DBCC PAGE — sabe quando a linha está na página e quando foi para LOB/ROW_OVERFLOW
5. **Decidir REBUILD vs REORGANIZE** com critério (não receita)
6. **Avaliar columnstore e Hekaton** como soluções específicas para problemas específicos
7. **Analisar log_reuse_wait_desc** sem consultar tabela em emergência
8. **Ler deadlock graph** e propor mitigação estrutural
9. **Escolher isolation level** entendendo trade-offs de version store
10. **Ler plano de execução** identificando gap Estimated vs Actual como sinal diagnóstico

### Próximo passo: Curso 03 – Performance Tuning

Internals foi o substrato. Tuning é a aplicação. No próximo curso da série:
- Sequência de diagnóstico padronizada (wait → memory → I/O → contention → plan)
- Query Store em produção (baselining, regressão, force plan)
- Anti-padrões de query writing
- Sistema de monitoring proativo
- Sessões dedicadas a casos de produção (cada aluno traz 1 caso)

### Como continuar estudando

1. Bob Ward — "SQL Server 2022 Revealed" (lê depois do curso, faz sentido)
2. Korotkevitch — Parte 1 (storage) como aprofundamento de capítulos 4-6
3. SQLskills (Paul Randal) — leitura semanal
4. **Seu próprio ambiente** — não há substituto. Cada incidente de produção é estudo de caso real.

### Errata e atualizações

Versões futuras desta apostila refletirão:
- Mudanças em SQL Server 2025+ (CE 200, novas otimizações)
- Feedback das cohorts (perguntas recorrentes viram seções)
- Casos de produção que iluminam pontos cegos

**Boas diagnósticas.**
