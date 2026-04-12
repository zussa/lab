# SQL Server Lab

Ambiente de laboratório para desenvolvimento, testes e treinamentos do SQL Server.
Infraestrutura via Docker Compose, scripts organizados por tema, cursos completos com apostilas.

## Estrutura

```
lab/
├── docker/
│   ├── sqlserver-2025/     # SQL Server 2025 Developer + WideWorldImporters
│   └── sqlserver-2022/     # SQL Server 2022 Developer + WideWorldImporters
├── tests/
│   ├── performance/        # Wait stats, top queries, missing indexes
│   ├── ha-dr/              # Backup, restore, Availability Groups
│   ├── security/           # Permissões, TDE, RLS, auditoria
│   └── features/           # Recursos novos por versão
└── cursos/
    ├── 01-fundamentos-sqlserver/   # T-SQL do zero ao intermediário
    └── 02-performance-tuning/      # Diagnóstico e tuning avançado
```

## Subindo o ambiente

### SQL Server 2025 (padrão)

```bash
cd docker/sqlserver-2025
cp .env.example .env
# Edite .env com uma senha forte
docker compose up -d

# Acompanhe o restore do WideWorldImporters (~2 min no primeiro run):
docker compose logs -f db-init
```

### SQL Server 2022 (alternativa estável)

```bash
cd docker/sqlserver-2022
cp .env.example .env
# Se 2025 já estiver na porta 1433, mude SQL_PORT=1434 no .env
docker compose up -d
docker compose logs -f db-init
```

### Conectando

| Parâmetro | Valor |
|---|---|
| Host | `localhost` |
| Porta | `1433` (ou conforme `.env`) |
| Usuário | `sa` |
| Senha | `SA_PASSWORD` do `.env` |
| Banco | `WideWorldImporters` |

Clients recomendados: **SSMS**, **Azure Data Studio**, **DBeaver**

## Gerenciamento

```bash
# Parar sem remover dados
docker compose stop

# Parar e remover containers (dados persistem no volume)
docker compose down

# Parar e apagar tudo incluindo volume (DESTRUTIVO)
docker compose down -v

# Forçar re-restore (remove o container init e sobe de novo)
docker compose rm -f db-init && docker compose up db-init
```

## Documentação

Toda documentação vive no Obsidian vault em:
```
/home/zussa/dev/obsidian/second-brain-h1/shared/databases/sqlserver-lab.md
```

## Banco de dados: WideWorldImporters

Banco de exemplo oficial da Microsoft. Empresa fictícia de importação/exportação.

| Schema | Conteúdo |
|---|---|
| `Sales` | Pedidos, clientes, faturas, linhas de venda |
| `Purchasing` | Fornecedores, ordens de compra |
| `Warehouse` | Estoque, produtos, grupos de produtos |
| `Application` | Cidades, países, pessoas, calendário |

Backup OLTP: ~220 MB | Restaurado em: `/var/opt/mssql/data/`
