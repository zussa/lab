# Curso 02 – SQL Server Internals

**Mentoria cohort live · 8 semanas · WideWorldImporters**
Primeiro curso da série **Performance & Tuning**.

---

## Por que este curso existe

A maior parte do material disponível sobre SQL Server ensina **receitas**: rebuild de índices em fragmentação > 30%, REORGANIZE para 5–30%, fillfactor 80% por padrão, `SET TRANSACTION ISOLATION LEVEL READ COMMITTED SNAPSHOT ON` para reduzir bloqueios.

Receitas funcionam até pararem de funcionar. Quando o ambiente foge do livro — NUMA, columnstore, RCSI explodindo tempdb, parameter sniffing assimétrico — o DBA receita-dependente trava.

Este curso ensina o **motor**. Quem entende internals diagnostica primeiro, decide depois.

---

## Pré-requisitos

- T-SQL básico (SELECT, JOINs, agregações) — equivalente ao **Curso 01 – Fundamentos do SQL Server**
- Familiaridade com SSMS ou Azure Data Studio
- Docker + Docker Compose para rodar o lab local

Não é pré-requisito ser DBA há X anos. É pré-requisito ter já aberto um SSMS e visto query lenta em produção.

---

## Como usar este material

1. **Apostila (`apostila.md`):** texto-base. Lê-se sequencialmente. Cada capítulo termina com exercícios sem solução.
2. **Scripts (`scripts/NN-*.sql`):** rodam contra o WideWorldImporters em SQL Server 2022 ou 2025. Cada script tem blocos numerados (`-- ── Bloco X.Y ──`) — execute bloco por bloco no SSMS (F5 com seleção).
3. **Exercícios (`exercicios/NN-*.md`):** desafios práticos. Sem solução publicada — para forçar reflexão.
4. **Cohort roadmap (`cohort-roadmap.md`):** cronograma das 8 sessões live. Para alunos da turma fechada.
5. **Referências (`referencias.md`):** bibliografia + links Microsoft Learn por capítulo.

---

## Estrutura

```
02-internals/
├── README.md                ← este arquivo
├── apostila.md              ← conteúdo principal (10 capítulos)
├── ementa.md                ← resumo executivo
├── cohort-roadmap.md        ← cronograma da mentoria
├── referencias.md           ← bibliografia
├── scripts/                 ← 10 scripts SQL (um por capítulo)
└── exercicios/              ← 5 desafios práticos + projeto final
```

---

## Setup do lab

```bash
cd /home/zussa/dev/lab/docker/sqlserver-2025
cp .env.example .env       # edite a senha
docker compose up -d
docker compose logs -f db-init   # aguarda WWI restaurar (~2min)
```

Conexão:
```
Server:   localhost,1433
User:     sa
Password: (do .env)
Database: WideWorldImporters
```

Ver [[../../../obsidian/second-brain-h1/shared/databases/sqlserver-lab|sqlserver-lab]] para detalhes do lab.

---

## Próximos cursos da série

| Curso | Tópico | Status |
|---|---|---|
| 02 – Internals | _este curso_ | Em produção |
| 03 – Performance Tuning | Wait stats, plan analysis, índices, parameter sniffing | Planejado |
| 04 – HA/DR | AG, FCI, log shipping, backups | Planejado |
| 05 – Segurança | Auditoria, criptografia, RLS, Always Encrypted | Planejado |
| 06 – SQL Server no AKS | Containers, operadores, persistência | Planejado |

---

## Contato e mentoria

Para participar de uma turma da cohort: ver `cohort-roadmap.md` e material de marketing em `shared/marketing/02-internals/` (segundo cérebro).
