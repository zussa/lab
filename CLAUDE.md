# Lab SQL Server — Instruções

## Contexto do projeto

**Leia antes de qualquer tarefa:**
`/home/zussa/dev/obsidian/second-brain-h1/QUICK-CONTEXT.md`

Documentação viva do lab vive no Obsidian — não re-derive o que já está lá.

## Estrutura resumida

```
docker/sqlserver-2025/   → SQL Server 2025 + WideWorldImporters
docker/sqlserver-2022/   → SQL Server 2022 + WideWorldImporters
tests/performance/       → scripts de diagnóstico prontos
tests/ha-dr|security|features/ → estrutura criada, scripts pendentes
cursos/01-fundamentos-sqlserver/ → apostila + scripts módulos 1–4
cursos/02-performance-tuning/    → estrutura, conteúdo pendente
```

## Convenções

- Scripts SQL: comentários em PT-BR, 3 seções (reprodução → diagnóstico → solução)
- Banco de referência: **WideWorldImporters** (salvo se tema exigir outro)
- Novos scripts de diagnóstico → `tests/performance/` com prefixo `NN-`
- Novos módulos de curso → `cursos/NN-nome/scripts/NN-tema.sql`

## Ao criar novo conteúdo

1. Script SQL no lab
2. Documentar em `obsidian/second-brain-h1/shared/databases/sqlserver-lab.md`
3. Verificar se gera post via skill `/dba-content`
4. Commitar o lab: `git add -A && git commit -m "feat: ..."`
5. Commitar o Obsidian: `cd ~/dev/obsidian && git add -A && git commit -m "docs: ..."`
