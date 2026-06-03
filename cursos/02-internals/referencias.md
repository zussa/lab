# Referências – SQL Server Internals

Bibliografia e fontes oficiais consultadas no preparo do curso. Ordenadas por relevância prática.

---

## Livros (essenciais)

### 1. Bob Ward — *Pro SQL Server on Linux & SQL Server 2022 Revealed* (Apress, 2022)
- **Por que:** Ward é Principal Architect SQL Server na Microsoft. O livro é o tratado moderno mais próximo da implementação atual.
- **Capítulos relevantes ao curso:**
  - Cap. 2 — SQL Server engine architecture
  - Cap. 4 — Memory and CPU
  - Cap. 5 — Performance and tuning
  - Cap. 9 — Query Processor + Intelligent Query Processing
- **Onde comprar:** Apress, Amazon

### 2. Bob Ward & Anthony Nocentino — *Azure SQL Revealed* (Apress, 2023)
- **Por que:** internals que mudam (ou não) entre on-prem e Azure SQL. Crítico para alunos com workload em Azure.
- **Capítulos chave:** 3 (engine), 5 (performance no PaaS), 7 (Hyperscale)

### 3. Kalen Delaney — *Microsoft SQL Server 2012 Internals* (Microsoft Press, 2013)
- **Por que:** referência canônica de storage engine. Apesar de "2012", os fundamentos de páginas, extents, allocation maps, B-tree não mudaram materialmente.
- **Capítulos chave:** 5 (logging/recovery), 6 (índices), 7 (storage engine), 8 (allocation), 11 (DBCC internals)
- **Limitação:** não cobre Columnstore moderno, Hekaton, Query Store, CE 2014+

### 4. Dmitri Korotkevitch — *Pro SQL Server Internals*, 2nd ed. (Apress, 2016)
- **Por que:** successor prático do Delaney; cobre 2014/2016 incluindo Hekaton e Columnstore. Estilo mais aplicado.
- **Capítulos chave:** Parte 1 inteira (storage + indexes), Parte 3 (locking, isolation), Parte 5 (Hekaton)

### 5. Itzik Ben-Gan — *T-SQL Querying* (Microsoft Press, 2015)
- **Por que:** ponto de encontro entre query writing e query processing. Caps 1-3 são leitura obrigatória para entender o que o optimizer faz.
- **Capítulos chave:** 1 (logical query processing), 2 (query tuning), 3 (multi-table queries)

### 6. Glenn Berry — *SQL Server Hardware* (Red Gate, e-book gratuito)
- **Por que:** sem entender hardware (CPU, memória, I/O, NUMA), internals fica abstrato.
- **Onde baixar:** redgate.com/simple-talk/books/

---

## Documentação Microsoft (oficial e atualizada)

### Architecture guides
- **Database Engine Architecture Guide:** [learn.microsoft.com/en-us/sql/relational-databases/databases/database-engine-architecture-guide](https://learn.microsoft.com/en-us/sql/relational-databases/databases/database-engine-architecture-guide)
- **Pages and Extents Architecture Guide:** [learn.microsoft.com/en-us/sql/relational-databases/pages-and-extents-architecture-guide](https://learn.microsoft.com/en-us/sql/relational-databases/pages-and-extents-architecture-guide)
- **Transaction Log Architecture and Management Guide:** [learn.microsoft.com/en-us/sql/relational-databases/sql-server-transaction-log-architecture-and-management-guide](https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-transaction-log-architecture-and-management-guide)
- **Memory Management Architecture Guide:** [learn.microsoft.com/en-us/sql/relational-databases/memory-management-architecture-guide](https://learn.microsoft.com/en-us/sql/relational-databases/memory-management-architecture-guide)
- **Thread and Task Architecture Guide:** [learn.microsoft.com/en-us/sql/relational-databases/thread-and-task-architecture-guide](https://learn.microsoft.com/en-us/sql/relational-databases/thread-and-task-architecture-guide)

### Indexes e storage
- **SQL Server Index Architecture and Design Guide:** [learn.microsoft.com/en-us/sql/relational-databases/sql-server-index-design-guide](https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-index-design-guide)
- **Columnstore indexes Overview:** [learn.microsoft.com/en-us/sql/relational-databases/indexes/columnstore-indexes-overview](https://learn.microsoft.com/en-us/sql/relational-databases/indexes/columnstore-indexes-overview)
- **In-Memory OLTP Overview:** [learn.microsoft.com/en-us/sql/relational-databases/in-memory-oltp/overview-and-usage-scenarios](https://learn.microsoft.com/en-us/sql/relational-databases/in-memory-oltp/overview-and-usage-scenarios)

### Locking, concurrency, isolation
- **Transaction Locking and Row Versioning Guide:** [learn.microsoft.com/en-us/sql/relational-databases/sql-server-transaction-locking-and-row-versioning-guide](https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-transaction-locking-and-row-versioning-guide)
- **Snapshot Isolation in SQL Server:** [learn.microsoft.com/en-us/dotnet/framework/data/adonet/sql/snapshot-isolation-in-sql-server](https://learn.microsoft.com/en-us/dotnet/framework/data/adonet/sql/snapshot-isolation-in-sql-server)

### Query processing
- **Query Processing Architecture Guide:** [learn.microsoft.com/en-us/sql/relational-databases/query-processing-architecture-guide](https://learn.microsoft.com/en-us/sql/relational-databases/query-processing-architecture-guide)
- **Cardinality Estimation:** [learn.microsoft.com/en-us/sql/relational-databases/performance/cardinality-estimation-sql-server](https://learn.microsoft.com/en-us/sql/relational-databases/performance/cardinality-estimation-sql-server)
- **Statistics:** [learn.microsoft.com/en-us/sql/relational-databases/statistics/statistics](https://learn.microsoft.com/en-us/sql/relational-databases/statistics/statistics)

---

## Blogs e referências online (gratuitas, profissionais)

### Paul Randal / Kimberly Tripp — SQLskills
- **Inside the Storage Engine series:** [sqlskills.com/blogs/paul/category/inside-the-storage-engine](https://www.sqlskills.com/blogs/paul/category/inside-the-storage-engine/)
- **Wait stats reference (the categorized list):** procurar "SQLskills Wait Stats"
- Paul foi o engineer da DBCC CHECKDB e tem autoridade ímpar em storage internals.

### Erik Darling Data
- Posts pragmáticos sobre query tuning, plan reading, parameter sniffing
- [erikdarling.com](https://www.erikdarling.com/)

### Brent Ozar
- sp_BlitzFirst, sp_Blitz — scripts de diagnóstico open-source
- [brentozar.com](https://www.brentozar.com/)

### Erland Sommarskog
- **Slow in the Application, Fast in SSMS** — referência clássica de parameter sniffing
- [sommarskog.se/query-plan-mysteries.html](http://www.sommarskog.se/query-plan-mysteries.html)

### Adam Machanic
- **sp_WhoIsActive** — script padrão da indústria para diagnóstico ao vivo
- [whoisactive.com](http://whoisactive.com)

### Bob Ward — GitHub
- [github.com/microsoft/bobsql](https://github.com/microsoft/bobsql)
- Demos do livro + scripts de internals

---

## DMVs e DBCCs por módulo (referência cruzada)

| Módulo | DMVs principais | DBCCs |
|---|---|---|
| 1 – Arquitetura | sys.dm_os_sys_info, sys.dm_os_loaded_modules, sys.configurations | — |
| 2 – SQLOS | sys.dm_os_schedulers, sys.dm_os_workers, sys.dm_os_tasks, sys.dm_os_nodes | — |
| 3 – Memory | sys.dm_os_memory_clerks, sys.dm_os_buffer_descriptors, sys.dm_exec_query_memory_grants, sys.dm_os_performance_counters | DBCC MEMORYSTATUS |
| 4 – Storage | sys.dm_db_database_page_allocations, sys.dm_db_index_physical_stats | DBCC PAGE, DBCC IND |
| 5 – Index I | sys.dm_db_index_physical_stats, sys.dm_db_index_operational_stats, sys.dm_db_index_usage_stats | DBCC SHOWCONTIG (deprecated, usar physical_stats) |
| 6 – Index II | sys.column_store_row_groups, sys.dm_db_column_store_row_group_physical_stats, sys.dm_db_xtp_table_memory_stats | — |
| 7 – Log + Recovery | sys.dm_db_log_info, sys.dm_db_log_space_usage, sys.databases (log_reuse_wait_desc) | DBCC LOGINFO, DBCC SQLPERF(LOGSPACE), DBCC OPENTRAN |
| 8 – Locking + Latches | sys.dm_tran_locks, sys.dm_os_waiting_tasks, sys.dm_exec_requests, sys.dm_os_latch_stats, sys.dm_os_spinlock_stats | — |
| 9 – Isolation | sys.dm_tran_version_store, sys.dm_tran_active_snapshot_database_transactions | — |
| 10 – Query Pipeline | sys.dm_exec_query_stats, sys.dm_exec_query_plan, sys.dm_exec_sql_text, sys.dm_exec_cached_plans, sys.stats, sys.stats_columns | DBCC SHOW_STATISTICS, DBCC FREEPROCCACHE |

---

## Como o curso usa as referências

- **Apostila** = síntese para leitura sequencial; não tenta substituir os livros
- **Scripts** = código testado; comentários referenciam o capítulo do livro quando aplicável
- **Live sessions** = discussão de aplicação prática; alunos chegam tendo lido o capítulo da apostila
- **Projeto final** = aluno consulta as referências para fundamentar análise técnica
