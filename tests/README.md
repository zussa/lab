# Tests

Coleção de scripts de diagnóstico, validação e stress organizados por tema.
Cada pasta é independente — os scripts funcionam contra qualquer instância
(2022 ou 2025) desde que o banco `WideWorldImporters` esteja presente.

## Estrutura

| Pasta | Foco |
|---|---|
| `performance/` | Wait stats, Query Store, planos, parameter sniffing |
| `ha-dr/` | Availability Groups, failover, backup/restore |
| `security/` | Permissões, auditoria, TDE, Row-Level Security |
| `features/` | Recursos novos por versão (JSON, Graph, Ledger, AI…) |

## Como usar

```sql
-- Conecte na instância do lab e rode o script desejado
-- Exemplo: SSMS > Abrir arquivo > tests/performance/01-wait-stats.sql
-- Ou via sqlcmd:
sqlcmd -S localhost,1433 -U sa -P <senha> -i tests/performance/01-wait-stats.sql
```

## Convenções de nomenclatura

```
NN-nome-descritivo.sql
NN = número de sequência (01, 02, ...)
```
