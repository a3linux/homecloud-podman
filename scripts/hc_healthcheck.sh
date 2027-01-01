#!/usr/bin/env bash
# hc_healthcheck.sh - sanity check and generate report for an existing deployment
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/scripts/hc_config.sh"

REPORT_FILE="${HOME}/hc_healthcheck_report_$(date +%Y%m%d_%H%M%S).txt"

echo "=== HomeCloud Healthcheck ==="
echo "Report: $REPORT_FILE"
{
echo "HomeCloud Healthcheck Report - $(date)"
echo "========================================"
echo "User: $(id -un)"
echo "APPS_PATH=$APPS_PATH LOGS_PATH=$LOGS_PATH DATA_PATH=$DATA_PATH"
echo ""

echo "--- Podman networks ---"
podman network ls 2>/dev/null || echo "(podman network ls unavailable)"
echo ""

echo "--- Quadlets deployed ---"
ls -1 "$SYSTEMD_CONFIG_DIR/"*.container 2>/dev/null | sed 's/^/  /' || echo "(none)"
echo ""

echo "--- Pod/container status (systemd --user) ---"
systemctl --user list-units --type=service --state=running 2>/dev/null | grep homecloud || echo "(no running homecloud services or systemd --user unavailable)"
echo ""

echo "--- Podman pod status ---"
podman pod ls --format '{{.Name}}\t{{.Status}}' 2>/dev/null || echo "(podman pod ls unavailable)"
echo ""

echo "--- Caddy socket activation ---"
systemctl --user status homecloud-lb-caddy.socket 2>/dev/null || echo "(Caddy socket unavailable)"
systemctl --user status homecloud-lb-caddy.service 2>/dev/null || echo "(Caddy service unavailable)"
echo ""

echo "--- Storage paths ---"
ls -ld "$APPS_PATH" "$LOGS_PATH" "$DATA_PATH" 2>/dev/null || echo "(paths not yet created)"
echo ""

echo "--- Credentials (systemd-credential) ---"
ls -1 "$HOME/.config/systemd/credentials" 2>/dev/null || echo "(none - run hc_cred.sh init)"
echo ""

echo "--- Container images ---"
podman images --format '{{.Repository}}\t{{.Tag}}\t{{.ID}}' 2>/dev/null || echo "(podman images unavailable)"
echo ""

echo "=== Healthcheck complete. Report: $REPORT_FILE ==="
} > "$REPORT_FILE" 2>&1
cat "$REPORT_FILE"
