#!/bin/bash
# run-all.sh — Orchestrates all FrigorificoABC SQL scripts in order.
# Usage:
#   Inside container (K8s init job): ./run-all.sh
#   Manually by DBA:                 SA_PASSWORD='...' ./run-all.sh

set -euo pipefail

SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
SERVER="localhost,1433"
DIR="$(dirname "$0")"
START_TIME=$(date +%s)

if [[ -z "${SA_PASSWORD:-}" ]]; then
    echo "ERROR: SA_PASSWORD environment variable is not set." >&2
    exit 1
fi

SCRIPTS=(
    "00-create-database.sql"
    "01-schema-producao.sql"
    "02-schema-estoque.sql"
    "03-schema-vendas.sql"
    "04-schema-qualidade.sql"
    "05-seed-reference.sql"
    "06-seed-producao.sql"
    "07-seed-estoque.sql"
    "08-seed-vendas.sql"
    "09-seed-qualidade.sql"
    "10-seed-security.sql"
)

echo "============================================================"
echo " FrigorificoABC — Seed Orchestrator"
echo " Server  : ${SERVER}"
echo " Started : $(date)"
echo "============================================================"

for script in "${SCRIPTS[@]}"; do
    script_path="${DIR}/${script}"

    if [[ ! -f "${script_path}" ]]; then
        echo ""
        echo "ERROR: Script not found: ${script_path}" >&2
        exit 1
    fi

    echo ""
    echo "--- Running: ${script} ---"
    script_start=$(date +%s)

    if "${SQLCMD}" \
        -S "${SERVER}" \
        -U sa \
        -P "${SA_PASSWORD}" \
        -i "${script_path}" \
        -b \
        -No; then
        script_end=$(date +%s)
        echo "OK: ${script} completed in $((script_end - script_start))s"
    else
        echo ""
        echo "ERROR: ${script} failed. Aborting." >&2
        exit 1
    fi
done

END_TIME=$(date +%s)
ELAPSED=$((END_TIME - START_TIME))

echo ""
echo "============================================================"
echo " All scripts completed in ${ELAPSED}s"
echo " Verifying row counts..."
echo "============================================================"

"${SQLCMD}" \
    -S "${SERVER}" \
    -U sa \
    -P "${SA_PASSWORD}" \
    -No \
    -b \
    -Q "
USE FrigorificoABC;
SET NOCOUNT OFF;
SELECT 'Producao.AnimalAbatido'      AS tabela, COUNT_BIG(*) AS linhas FROM Producao.AnimalAbatido;
SELECT 'Estoque.MovimentacaoEstoque' AS tabela, COUNT_BIG(*) AS linhas FROM Estoque.MovimentacaoEstoque;
SELECT 'Vendas.Pedido'               AS tabela, COUNT_BIG(*) AS linhas FROM Vendas.Pedido;
SELECT 'Qualidade.InspecaoSIF'       AS tabela, COUNT_BIG(*) AS linhas FROM Qualidade.InspecaoSIF;
"

echo ""
echo "============================================================"
echo " FrigorificoABC seed DONE at $(date)"
echo "============================================================"
