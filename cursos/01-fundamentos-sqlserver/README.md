# Curso 01 – Fundamentos do SQL Server

**Nível:** Iniciante → Intermediário
**Banco de dados:** WideWorldImporters (OLTP)
**Duração estimada:** 8–12 horas

## Objetivo

Dominar os fundamentos da linguagem T-SQL e da arquitetura do SQL Server,
com foco em consultas práticas sobre dados reais.

## Módulos

| # | Módulo | Script | Apostila |
|---|---|---|---|
| 1 | Explorando o Ambiente | `scripts/01-explorando-ambiente.sql` | Cap. 1 |
| 2 | SELECT Básico | `scripts/02-select-basico.sql` | Cap. 2 |
| 3 | JOINs | `scripts/03-joins.sql` | Cap. 3 |
| 4 | Agregações e GROUP BY | `scripts/04-agregacoes.sql` | Cap. 4 |
| 5 | Subqueries e CTEs | `scripts/05-subqueries-cte.sql` | Cap. 5 |
| 6 | DML (INSERT/UPDATE/DELETE) | `scripts/06-dml.sql` | Cap. 6 |
| 7 | DDL e Constraints | `scripts/07-ddl.sql` | Cap. 7 |

## Apostila completa

Veja [apostila.md](./apostila.md) para teoria, exemplos comentados e exercícios.

## Como usar

1. Inicie o ambiente Docker (ver `cursos/README.md`)
2. Conecte ao SQL Server com seu cliente preferido
3. Abra o script do módulo e execute bloco por bloco
4. Consulte a apostila para teoria e contexto
5. Complete os exercícios ao final de cada módulo

## Banco de dados: WideWorldImporters

Empresa fictícia de importação/exportação. Esquemas principais:

- **Sales** — pedidos, clientes, faturas
- **Purchasing** — fornecedores, ordens de compra
- **Warehouse** — estoque, produtos
- **Application** — tabelas de suporte (cidades, pessoas, países)
