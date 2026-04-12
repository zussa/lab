# Cursos SQL Server

Cursos práticos com apostilas e scripts baseados no banco **WideWorldImporters**.
Cada curso é autocontido — siga o `README.md` da pasta do curso para o roteiro.

## Cursos disponíveis

| # | Curso | Nível | Status |
|---|---|---|---|
| 01 | [Fundamentos do SQL Server](./01-fundamentos-sqlserver/) | Iniciante → Intermediário | Em andamento |
| 02 | [Performance Tuning](./02-performance-tuning/) | Intermediário → Avançado | Planejado |
| 03 | Alta Disponibilidade (AG + FCI) | Avançado | Planejado |
| 04 | Segurança e Compliance | Intermediário | Planejado |
| 05 | SQL Server no Kubernetes (AKS) | Avançado | Planejado |

## Pré-requisito

Todos os cursos assumem que o ambiente Docker está rodando com WideWorldImporters:

```bash
cd ../docker/sqlserver-2025   # ou sqlserver-2022
cp .env.example .env
# edite .env com sua senha
docker compose up -d
# aguarde o db-init concluir (~2 min no primeiro run)
docker compose logs -f db-init
```

## Ferramentas recomendadas

- **SSMS** (Windows) ou **Azure Data Studio** (cross-plataforma)
- **DBeaver** — client gratuito e cross-plataforma
- **sqlcmd** — para executar scripts via terminal
