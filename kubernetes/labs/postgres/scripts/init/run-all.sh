#!/bin/sh
set -eu

PSQL="psql -h ${PGHOST} -p ${PGPORT:-5432} -U ${PGUSER} -v ON_ERROR_STOP=1"
DIR=/scripts

log() { echo "[$(date '+%H:%M:%S')] $*"; }

log "=== 00 create-db (contra postgres) ==="
$PSQL -d postgres -f "$DIR/00-create-db.sql"

log "=== 01 schema-catalog ==="
$PSQL -d marketplace -f "$DIR/01-schema-catalog.sql"

log "=== 02 schema-sales ==="
$PSQL -d marketplace -f "$DIR/02-schema-sales.sql"

log "=== 03 schema-social ==="
$PSQL -d marketplace -f "$DIR/03-schema-social.sql"

log "=== 05 seed-reference ==="
$PSQL -d marketplace -f "$DIR/05-seed-reference.sql"

log "=== 06 seed-catalog (500K produtos) ==="
$PSQL -d marketplace -f "$DIR/06-seed-catalog.sql"

log "=== 07 seed-sales (200K customers + 15M orders + 30M items) ==="
$PSQL -d marketplace -f "$DIR/07-seed-sales.sql"

log "=== 08 seed-events (20M events) ==="
$PSQL -d marketplace -f "$DIR/08-seed-events.sql"

log "=== 09 seed-social (2M reviews) ==="
$PSQL -d marketplace -f "$DIR/09-seed-social.sql"

log "=== 04 indexes (GIN/BRIN/BTree/GiST) ==="
$PSQL -d marketplace -f "$DIR/04-indexes.sql"

log "=== CONCLUÍDO ==="
$PSQL -d marketplace -c "
SELECT schemaname, relname, n_live_tup AS rows
FROM pg_stat_user_tables
WHERE schemaname IN ('catalog','sales','social')
ORDER BY n_live_tup DESC;"
