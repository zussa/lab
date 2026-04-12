# Features – Recursos por Versão

Testes focados em funcionalidades específicas de cada versão do SQL Server.
Útil para comparar comportamento entre 2022 e 2025.

| Script (a criar) | Versão Mínima | Recurso |
|---|---|---|
| `01-json-support.sql` | 2016+ | JSON nativos (FOR JSON, OPENJSON) |
| `02-graph-tables.sql` | 2017+ | Graph Tables (nós e arestas) |
| `03-intelligent-qp.sql` | 2019+ | Intelligent Query Processing |
| `04-ledger.sql` | 2022+ | Ledger Tables (blockchain-like audit) |
| `05-dop-feedback.sql` | 2022+ | DOP Feedback |
| `06-ce-feedback.sql` | 2022+ | Cardinality Estimation Feedback |
| `07-ai-features.sql` | 2025+ | AI / Vector search (novo em 2025) |

> Scripts serão adicionados conforme os labs forem executados.
> Para 2025, verifique novidades em: https://learn.microsoft.com/sql/sql-server/
