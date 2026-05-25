#!/usr/bin/env bash
# =============================================================================
# setup-pmm-exporter.sh — FrigorificoABC
# Registers the SQL Server K8s instance in PMM and creates the monitoring login.
# =============================================================================
set -euo pipefail

K8S_NODE_IP="${K8S_NODE_IP:-<k8s-node-ip>}"
K8S_NODEPORT="${K8S_NODEPORT:-31433}"
SA_PASSWORD="${SA_PASSWORD:-}"
PMM_HOST="${PMM_HOST:-pmm.h1-private-server}"
PMM_USER="${PMM_USER:-admin}"
PMM_PASSWORD="${PMM_PASSWORD:-admin}"

PMM_MONITOR_USER="pmm_monitor"
PMM_MONITOR_PASSWORD="PmmMonitor@2024!"

echo "============================================================"
echo " PMM — SQL Server Exporter Setup (FrigorificoABC)"
echo "============================================================"
echo ""
echo "Target SQL Server : ${K8S_NODE_IP}:${K8S_NODEPORT}"
echo "PMM host          : http://${PMM_HOST}"
echo ""

# -----------------------------------------------------------------------------
# Step 1 — Create pmm_monitor login in SQL Server
# -----------------------------------------------------------------------------
echo ">>> Step 1: Creating pmm_monitor login in SQL Server..."

if [ -z "${SA_PASSWORD}" ]; then
  echo "    WARNING: SA_PASSWORD not set — skipping automated login creation."
  echo ""
  echo "    Run manually in SQL Server Management Studio or sqlcmd:"
  echo ""
  cat <<'SQL'
    -- Run this on the FrigorificoABC SQL Server instance
    IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'pmm_monitor')
    BEGIN
        CREATE LOGIN pmm_monitor WITH PASSWORD = 'PmmMonitor@2024!';
        GRANT VIEW SERVER STATE TO pmm_monitor;
        GRANT VIEW ANY DATABASE TO pmm_monitor;
        PRINT 'pmm_monitor login created successfully.';
    END
    ELSE
    BEGIN
        PRINT 'pmm_monitor login already exists — skipping.';
    END
SQL
else
  if ! command -v sqlcmd &>/dev/null; then
    echo "    ERROR: sqlcmd not found in PATH. Install mssql-tools or run from inside the container."
    exit 1
  fi
  echo "    SA_PASSWORD is set — connecting via sqlcmd..."
  sqlcmd \
    -S "${K8S_NODE_IP},${K8S_NODEPORT}" \
    -U sa \
    -P "${SA_PASSWORD}" \
    -No \
    2>&1 <<SQL
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'pmm_monitor')
BEGIN
    CREATE LOGIN pmm_monitor WITH PASSWORD = '${PMM_MONITOR_PASSWORD}';
    GRANT VIEW SERVER STATE TO pmm_monitor;
    GRANT VIEW ANY DATABASE TO pmm_monitor;
    PRINT 'pmm_monitor login created successfully.';
END
ELSE
BEGIN
    PRINT 'pmm_monitor login already exists -- skipping.';
END
GO
SQL
  echo "    Done."
fi

echo ""

# -----------------------------------------------------------------------------
# Step 2 — PMM UI instructions (pmm-admin is not available externally)
# -----------------------------------------------------------------------------
echo ">>> Step 2: Register the service in PMM"
echo ""
echo "    PMM does not expose a stable external REST API for service registration."
echo "    Use the PMM web UI or run pmm-admin inside the pmm-server container."
echo ""
echo "    --- Option A: PMM Web UI ---"
echo "    1. Open http://${PMM_HOST}  (${PMM_USER} / ${PMM_PASSWORD})"
echo "    2. Navigate to: PMM → Configuration → Add Service → Microsoft SQL Server"
echo "    3. Fill in:"
echo "         Hostname : ${K8S_NODE_IP}"
echo "         Port     : ${K8S_NODEPORT}"
echo "         Username : ${PMM_MONITOR_USER}"
echo "         Password : ${PMM_MONITOR_PASSWORD}"
echo "         Service name: frigorifico-sqlserver"
echo "    4. Enable Query Analytics (QAN) if available for MSSQL."
echo "    5. Click Add Service."
echo ""
echo "    --- Option B: pmm-admin inside the container ---"
echo "    Run the following on the Docker host:"
echo ""
cat <<CMD
    docker exec h1-pmm-server pmm-admin add mssql \\
      --host ${K8S_NODE_IP} \\
      --port ${K8S_NODEPORT} \\
      --username ${PMM_MONITOR_USER} \\
      --password '${PMM_MONITOR_PASSWORD}' \\
      --service-name frigorifico-sqlserver
CMD
echo ""

# -----------------------------------------------------------------------------
# Step 3 — Verify via PMM API
# -----------------------------------------------------------------------------
echo ">>> Step 3: Verify registration via PMM API"
echo ""
echo "    curl -s -u ${PMM_USER}:${PMM_PASSWORD} \\"
echo "      http://${PMM_HOST}/v1/inventory/Services?service_type=SERVICE_TYPE_MSSQL_SERVICE \\"
echo "      | jq '.services[] | {service_id, service_name, address, port}'"
echo ""
echo "============================================================"
echo " Setup complete (or instructions printed above)."
echo "============================================================"
