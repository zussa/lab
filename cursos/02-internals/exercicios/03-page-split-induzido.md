# Exercício 3 — Page Split Induzido e Medido

**Módulo:** 4 (Storage) + 5 (Index I)
**Tempo estimado:** 90 minutos
**Pré-requisitos:** lab; leitura módulos 4-5; script 05-index-btree-heap.sql

---

## Contexto

Sua função é demonstrar, em ambiente controlado, **o custo concreto de page splits ruins**. Você vai apresentar isso para a equipe de devs que insiste em usar `UNIQUEIDENTIFIER` como clustering key.

## Objetivo

Criar duas tabelas idênticas em volume, mas com diferença de clustering strategy:
- **Tabela A:** clustered IDENTITY (good splits — só no final)
- **Tabela B:** clustered NEWID() (bad splits — em qualquer lugar)

Medir: log gerado, fragmentação, latência de INSERT.

---

## Passos

### Passo 1 — Setup (10min)

Crie no LAB:

```sql
USE WideWorldImporters;
GO

DROP TABLE IF EXISTS dbo.SplitGood;
DROP TABLE IF EXISTS dbo.SplitBad;
GO

CREATE TABLE dbo.SplitGood (
    Id      INT IDENTITY PRIMARY KEY,
    Payload VARCHAR(200) NOT NULL,
    Created DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

CREATE TABLE dbo.SplitBad (
    Id      UNIQUEIDENTIFIER NOT NULL DEFAULT NEWID() PRIMARY KEY,
    Payload VARCHAR(200) NOT NULL,
    Created DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);
GO
```

### Passo 2 — Inserir 100k linhas em cada (15min)

Use loops idênticos. Meça o tempo e log gerado.

```sql
-- Snapshot ANTES (log)
DECLARE @logBefore BIGINT = (SELECT used_log_space_in_bytes FROM sys.dm_db_log_space_usage);
DECLARE @t1 DATETIME2 = SYSDATETIME();

-- INSERT bulk em SplitGood
INSERT INTO dbo.SplitGood (Payload)
SELECT TOP 100000 REPLICATE('X', 150)
FROM sys.all_objects a CROSS JOIN sys.all_objects b;

DECLARE @t2 DATETIME2 = SYSDATETIME();
DECLARE @logAfter BIGINT = (SELECT used_log_space_in_bytes FROM sys.dm_db_log_space_usage);

SELECT
    DATEDIFF(MS, @t1, @t2) AS [SplitGood Duration ms],
    (@logAfter - @logBefore) / 1024.0 / 1024 AS [SplitGood Log MB];
```

Repita para `dbo.SplitBad`.

| Tabela | Duração (ms) | Log gerado (MB) |
|---|---|---|
| SplitGood | | |
| SplitBad | | |

### Passo 3 — Medir fragmentação resultante (10min)

```sql
SELECT
    OBJECT_NAME(object_id)              AS [Tabela],
    index_type_desc,
    page_count,
    avg_fragmentation_in_percent,
    avg_page_space_used_in_percent
FROM sys.dm_db_index_physical_stats(
    DB_ID('WideWorldImporters'),
    OBJECT_ID('dbo.SplitGood'),
    NULL, NULL, 'DETAILED'
)
UNION ALL
SELECT
    OBJECT_NAME(object_id),
    index_type_desc,
    page_count,
    avg_fragmentation_in_percent,
    avg_page_space_used_in_percent
FROM sys.dm_db_index_physical_stats(
    DB_ID('WideWorldImporters'),
    OBJECT_ID('dbo.SplitBad'),
    NULL, NULL, 'DETAILED'
);
```

Documente:
- Fragmentation % SplitGood: __
- Fragmentation % SplitBad: __
- Page count SplitGood: __
- Page count SplitBad: __
- Page space used SplitGood: __
- Page space used SplitBad: __

### Passo 4 — Page splits counters (10min)

Use **bloco 5.4** filtrando essas duas tabelas. Compare:

| Métrica | SplitGood | SplitBad |
|---|---|---|
| leaf_allocation_count | | |
| leaf_page_merge_count | | |
| range_scan_count | | |

### Passo 5 — Comparar tamanho final em disco (10min)

```sql
SELECT
    OBJECT_NAME(p.object_id) AS [Tabela],
    SUM(au.total_pages) * 8 / 1024.0 AS [MB]
FROM sys.partitions p
JOIN sys.allocation_units au ON au.container_id = p.partition_id
WHERE p.object_id IN (OBJECT_ID('dbo.SplitGood'), OBJECT_ID('dbo.SplitBad'))
GROUP BY p.object_id;
```

### Passo 6 — Análise (15min)

Responda:

1. Qual gerou mais log? Por que tecnicamente (em termos de page splits)?
2. Qual ocupa mais espaço em disco para o mesmo volume de dados? Por quê?
3. Em queries de leitura por chave (`WHERE Id = ?`), qual seria mais lenta? Justifique.
4. Em queries de range (`WHERE Created BETWEEN x AND y`), qual seria mais lenta?

### Passo 7 — Carrossel didático (10min)

Sintetize em 6 slides para LinkedIn:
- Slide 1: o problema (clustering por GUID aleatório)
- Slides 2-5: 4 métricas com números concretos do seu teste
- Slide 6: a conclusão técnica + recomendação

### Cleanup

```sql
DROP TABLE dbo.SplitGood;
DROP TABLE dbo.SplitBad;
```

---

## Critérios de avaliação

- [ ] Medições reproduzíveis (números reportados, não estimativas)
- [ ] Análise conecta page splits a log gerado e ao tamanho final
- [ ] Reconhece que SplitBad não é sempre ruim (use cases válidos para GUID)

## Anti-padrões

- ❌ Comparar antes/depois sem snapshot inicial
- ❌ Concluir "GUID é sempre ruim" sem nuance (sequential GUID existe; merge em sistemas distribuídos requer chaves não-correlatas)
- ❌ Esquecer cleanup

---

## Submissão

Discord `#exercicio-03` com tabela de resultados + carrossel.
