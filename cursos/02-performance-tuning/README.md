# Curso 02 – Performance Tuning no SQL Server

**Nível:** Intermediário → Avançado
**Banco de dados:** WideWorldImporters (OLTP)
**Pré-requisito:** Curso 01 ou conhecimento equivalente de T-SQL

## Objetivo

Diagnosticar, analisar e resolver problemas de performance em ambientes SQL Server
usando ferramentas nativas: DMVs, Query Store, planos de execução e índices.

## Módulos planejados

| # | Módulo | Conteúdo |
|---|---|---|
| 1 | Fundamentos de Performance | Arquitetura de execução, buffer pool, checkpoints |
| 2 | Planos de Execução | Lendo planos, operadores custosos, estimativas |
| 3 | Índices | B-Tree, columnstore, covering indexes, fragmentação |
| 4 | Wait Statistics | Identificando gargalos: CPU, I/O, Lock, Memory |
| 5 | Query Store | Captura, regressões, forçar planos |
| 6 | Parameter Sniffing | Diagnóstico e soluções |
| 7 | Tempdb e Work Tables | Spills, versioning, otimizações |

## Status

> Em construção. Scripts do módulo 4 já disponíveis em `../../tests/performance/`.
> Apostila e scripts serão adicionados progressivamente.
