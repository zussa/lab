# Ementa – SQL Server Internals

**Curso 02 · Série Performance & Tuning**
Duração: 8 semanas · Carga horária: 16h live + ~30h estudo individual + projeto final

---

## Objetivo

Ao final do curso, o aluno consegue:

1. **Diagnosticar** problemas de performance em SQL Server identificando a camada do motor envolvida (SQLOS, memória, storage, log, locking, isolamento, query processor) — sem aplicar receita cega.
2. **Ler e interpretar** wait stats, plan handles, statistics, version store, allocation maps e log_reuse_wait_desc com fluência.
3. **Justificar tecnicamente** decisões de tuning para um time não-DBA (CTO, dev, gerente), conectando internals a impacto de negócio.
4. **Aplicar framework de diagnóstico** estruturado (wait → memory → I/O → contention → plan) em qualquer ambiente SQL Server, on-prem ou Azure SQL.

---

## Módulos

| # | Módulo | Saída concreta |
|---|---|---|
| 1 | História e Arquitetura Geral | Sabe quando uma feature foi introduzida e por que existe (Yukon, Hekaton, Query Store) |
| 2 | SQLOS | Diagnostica CPU pressure via signal_wait e runnable queue |
| 3 | Memory Architecture | Lê memory clerks e identifica RESOURCE_SEMAPHORE root cause |
| 4 | Storage Internals | Inspeciona página via DBCC PAGE; diagnostica contenção de PFS no tempdb |
| 5 | Index Internals I (Heap + B-tree) | Decide REBUILD vs REORGANIZE com critério; detecta page splits ruins |
| 6 | Index Internals II (Columnstore + In-Memory) | Identifica candidato para columnstore; entende quando Hekaton resolve latch contention |
| 7 | Transaction Log e Recovery | Analisa log_reuse_wait_desc; dimensiona VLFs corretamente |
| 8 | Locking e Latching | Lê deadlock graph; distingue latch (físico) de lock (lógico) |
| 9 | Isolation Levels e Versioning | Escolhe nível de isolamento por carga; dimensiona impacto de RCSI no tempdb |
| 10 | Query Processing Pipeline | Lê plano de execução com fluência; identifica problema de cardinality estimation |

---

## Metodologia

- **Cohort fechada** (8-15 alunos por turma) — não é curso self-paced
- **1 sessão live por semana** (2h: 90min conteúdo + 30min discussão de casos)
- **Apostila + scripts SQL** entre sessões — estudo prévio obrigatório
- **Exercícios práticos** ao longo do curso (4 + projeto final)
- **Projeto final aplicado** ao ambiente real do aluno — apresentação na semana 8
- **Discord + Q&A pós-curso** (90 dias)

---

## Avaliação e certificado

- Entrega dos 4 exercícios (não-obrigatório, mas recomendado)
- Apresentação do projeto final na sessão 8 (15min)
- Certificado de conclusão emitido após apresentação do projeto

---

## O que este curso NÃO cobre

- T-SQL básico (sintaxe SELECT, JOIN, DML) → ver Curso 01
- HA/DR (Availability Groups, FCI, log shipping) → ver Curso 04
- Tuning tático específico (Query Store, missing indexes) → ver Curso 03 (próximo da série)
- Administração operacional (instalação, patching, jobs) → fora do escopo
- PostgreSQL ou outros engines → conceitos análogos mas internals divergentes

---

## Para quem é

- DBA generalista que quer subir o nível técnico
- DBA junior que vai assumir produção crítica
- Dev sênior que precisa entender o banco que ele usa
- Tech lead/arquiteto que decide entre soluções de dados

## Para quem não é

- Iniciante absoluto em SQL (fazer Curso 01 antes)
- Quem busca "fórmulas prontas" — este curso ensina raciocínio
- Quem usa apenas Cosmos/DynamoDB/MongoDB sem SQL Server na vida
