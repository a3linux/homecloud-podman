#!/usr/bin/env bash
# hc_database_dump.sh - dump and backup databases (PostgreSQL, MariaDB)
# Per docs/DESIGN.md: backup scope includes RDS exports; recovery relies on restoring these.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/scripts/hc_config.sh"

BACKUP_DIR="${BACKUP_DIR:-$DATA_PATH/backups/databases}"
mkdir -p "$BACKUP_DIR"

TIMESTAMP=$(date +%Y%m%d_%H%M%S)

echo "=== Database Dump ==="
echo "Backup dir: $BACKUP_DIR"

# PostgreSQL dump
if podman pod exists homecloud-rds 2>/dev/null; then
  echo "--- Dumping PostgreSQL ---"
  # Read password from credential if available
  PGPASS_FILE="${HOME}/.config/systemd/credentials/rds/postgresql_password"
  if [[ -f "$PGPASS_FILE" ]]; then
    export PGPASSWORD=$(cat "$PGPASS_FILE")
  fi
  podman exec -it homecloud-rds-postgresql pg_dumpall -U postgres 2>/dev/null > "$BACKUP_DIR/postgresql_${TIMESTAMP}.sql" \
    && echo "  postgresql_${TIMESTAMP}.sql dumped" \
    || echo "  (skip) PostgreSQL not ready or auth required"
  unset PGPASSWORD
else
  echo "  (skip) homecloud-rds pod not present"
fi

# MariaDB dump
if podman pod exists homecloud-rds 2>/dev/null; then
  echo "--- Dumping MariaDB ---"
  # Read password from credential if available
  MYSQL_PWD_FILE="${HOME}/.config/systemd/credentials/rds/mariadb_password"
  if [[ -f "$MYSQL_PWD_FILE" ]]; then
    export MYSQL_PWD=$(cat "$MYSQL_PWD_FILE")
  fi
  podman exec -it homecloud-rds-mariadb mysqldump --all-databases 2>/dev/null > "$BACKUP_DIR/mariadb_${TIMESTAMP}.sql" \
    && echo "  mariadb_${TIMESTAMP}.sql dumped" \
    || echo "  (skip) MariaDB not ready or auth required"
  unset MYSQL_PWD
else
  echo "  (skip) homecloud-rds pod not present"
fi

echo "=== Database dumps complete in $BACKUP_DIR ==="
echo "Recovery: restore from these exports plus DATA_PATH and systemd stocks."
