#!/bin/bash
# restore-wwi.sh
# Baixa e restaura WideWorldImporters (OLTP) no SQL Server.
# Idempotente: não refaz o restore se o banco já existir.
# ──────────────────────────────────────────────────────────
set -euo pipefail

BACKUP_URL="https://github.com/Microsoft/sql-server-samples/releases/download/wide-world-importers-v1.0/WideWorldImporters-Full.bak"
BACKUP_FILE="/var/opt/mssql/backup/WideWorldImporters-Full.bak"
SQL_HOST="${SQL_HOST:-sqlserver}"
SA_PASSWORD="${SA_PASSWORD:?Variável SA_PASSWORD não definida}"

log() { echo "[$(date +'%H:%M:%S')] $*"; }

# ── Localiza sqlcmd ────────────────────────────────────────
find_sqlcmd() {
  for p in /opt/mssql-tools18/bin/sqlcmd /opt/mssql-tools/bin/sqlcmd; do
    [ -f "$p" ] && echo "$p" && return
  done
}

SQLCMD=$(find_sqlcmd)
if [ -z "${SQLCMD:-}" ]; then
  log "ERRO: sqlcmd não encontrado nos paths conhecidos."
  exit 1
fi
log "sqlcmd: $SQLCMD"

# ── Garante curl disponível ────────────────────────────────
if ! command -v curl &>/dev/null; then
  log "Instalando curl..."
  apt-get update -qq && apt-get install -y -q curl
fi

# ── Aguarda SQL Server estar acessível ────────────────────
log "Aguardando SQL Server em '$SQL_HOST'..."
RETRIES=0
until "$SQLCMD" -S "$SQL_HOST" -U sa -P "$SA_PASSWORD" -No -Q "SELECT 1" &>/dev/null; do
  RETRIES=$((RETRIES + 1))
  if [ "$RETRIES" -ge 20 ]; then
    log "ERRO: SQL Server não respondeu após $RETRIES tentativas."
    exit 1
  fi
  log "  Não disponível (tentativa $RETRIES/20). Aguardando 5s..."
  sleep 5
done
log "SQL Server disponível."

# ── Verifica se WideWorldImporters já existe ───────────────
DB_EXISTS=$("$SQLCMD" -S "$SQL_HOST" -U sa -P "$SA_PASSWORD" -No -h -1 -Q \
  "SET NOCOUNT ON; SELECT COUNT(1) FROM sys.databases WHERE name = 'WideWorldImporters';" \
  2>/dev/null | tr -d '[:space:]')

if [ "${DB_EXISTS}" = "1" ]; then
  log "WideWorldImporters já existe — nada a fazer."
  exit 0
fi

# ── Baixa backup se necessário ─────────────────────────────
if [ ! -f "$BACKUP_FILE" ]; then
  log "Baixando WideWorldImporters-Full.bak (~220 MB)..."
  curl -fL --progress-bar -o "$BACKUP_FILE" "$BACKUP_URL"
  log "Download concluído: $(du -sh "$BACKUP_FILE" | cut -f1)"
else
  log "Backup já presente em $BACKUP_FILE — pulando download."
fi

# ── Restaura ───────────────────────────────────────────────
log "Iniciando RESTORE DATABASE WideWorldImporters..."
"$SQLCMD" -S "$SQL_HOST" -U sa -P "$SA_PASSWORD" -No -Q "
RESTORE DATABASE [WideWorldImporters]
FROM  DISK = N'/var/opt/mssql/backup/WideWorldImporters-Full.bak'
WITH
  MOVE N'WWI_Primary'         TO N'/var/opt/mssql/data/WideWorldImporters.mdf',
  MOVE N'WWI_UserData'        TO N'/var/opt/mssql/data/WideWorldImporters_UserData.ndf',
  MOVE N'WWI_Log'             TO N'/var/opt/mssql/data/WideWorldImporters_log.ldf',
  MOVE N'WWI_InMemory_Data_1' TO N'/var/opt/mssql/data/WideWorldImporters_InMemory',
  STATS = 5,
  REPLACE;
"

# ── Validação pós-restore ──────────────────────────────────
log "Verificando restore..."
"$SQLCMD" -S "$SQL_HOST" -U sa -P "$SA_PASSWORD" -No -Q "
SELECT
    name           AS [Database],
    state_desc     AS [Estado],
    recovery_model_desc AS [Recovery]
FROM sys.databases
WHERE name = 'WideWorldImporters';

-- Contagem rápida para validar dados
USE [WideWorldImporters];
SELECT
    'Sales.Orders'    AS [Tabela], COUNT(*) AS [Linhas] FROM Sales.Orders    UNION ALL
SELECT 'Sales.Customers',                                COUNT(*) FROM Sales.Customers UNION ALL
SELECT 'Warehouse.StockItems',                           COUNT(*) FROM Warehouse.StockItems;
"

log "=================================================="
log "WideWorldImporters restaurado com sucesso!"
log "Conecte em: sqlserver=$SQL_HOST:1433"
log "User: sa  |  Senha: (SA_PASSWORD do .env)"
log "=================================================="
