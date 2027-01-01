#!/usr/bin/env bash
# hc_app_init.sh - per-application one-time initialization & optimizations
# Runs after hc_init.sh and after any redeploy. Idempotent - safe to re-run.
# Per CONFIGURATION.md: handles directory setup, one-time DB init, dev certs,
# permission fixes on mounted volumes. Customize per-application blocks below.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/scripts/hc_config.sh"

log() { echo "[hc_app_init] $*"; }

echo "=== Application Initialization ==="
echo "APPS_PATH=$APPS_PATH LOGS_PATH=$LOGS_PATH DATA_PATH=$DATA_PATH"

# ---------------------------------------------------------------------------
# Ensure the standard <service>/<application>/{config,data} directories exist
# ---------------------------------------------------------------------------
ensure_app_dirs() {
  local svc="$1" app="$2"
  mkdir -p "$APPS_PATH/$svc/$app/config" "$APPS_PATH/$svc/$app/data"
  log "Ensured $svc/$app/{config,data}"
}

# ---------------------------------------------------------------------------
# Nextcloud: prepare data dir (default DATA_PATH/cloud/nextcloud per DESIGN.md)
# ---------------------------------------------------------------------------
init_nextcloud() {
  log "Nextcloud: preparing data directory"
  mkdir -p "$DATA_PATH/cloud/nextcloud/data" \
           "$APPS_PATH/cloud/nextcloud/config" \
           "$LOGS_PATH/cloud/nextcloud"
  chmod 755 "$DATA_PATH/cloud/nextcloud/data" 2>/dev/null || true
  log "Nextcloud data dir ready at $DATA_PATH/cloud/nextcloud/data"
}

# ---------------------------------------------------------------------------
# Caddy: generate dev self-signed SAN certificate for homecloud.local
# ---------------------------------------------------------------------------
init_caddy_certs() {
  local cert_dir="$APPS_PATH/lb/caddy/certs"
  mkdir -p "$cert_dir"
  if [[ ! -f "$cert_dir/homecloud.local.crt" ]]; then
    log "Caddy: generating dev SAN certificate for homecloud.local"
    # Placeholder: generate via Caddy or openssl and place cert/key here.
    # Caddy picks up certs from this dir on (re)start.
    log "Caddy dev certificate placeholder - implement cert generation as needed."
  else
    log "Caddy dev certificate already present."
  fi
}

# ---------------------------------------------------------------------------
# Redis: single-process, no init needed.
# ---------------------------------------------------------------------------
init_redis() {
  log "Redis: no initialization required."
}

# ---------------------------------------------------------------------------
# RDS: databases are initialized on first container start by the official
# images. Credentials come from systemd-credential via hc_cred.sh.
# ---------------------------------------------------------------------------
init_rds() {
  log "RDS: databases initialize on first start; credentials via systemd-credential."
}

# ---------------------------------------------------------------------------
# Permission fix: ensure mounted volumes are owned by the running user so
# rootless Podman can read/write them.
# ---------------------------------------------------------------------------
fix_volume_permissions() {
  log "Fixing volume permissions for user $(id -un)"
  for d in "$APPS_PATH" "$LOGS_PATH" "$DATA_PATH"; do
    if [[ -d "$d" ]]; then
      chown -R "$(id -un):$(id -g)" "$d" 2>/dev/null || true
    fi
  done
  log "Volume permissions fixed."
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
  # Create standard app dirs for each deployed service
  for appdef in \
    "cloud:nextcloud" \
    "office:euro-office" \
    "monitor:prometheus" "monitor:grafana" "monitor:loki" \
    "auth:authentik" \
    "vault:vaultwarden" \
    "wiki:wikijs" \
    "media:navidrone" "media:jellyfin" "media:kavita" "media:photoprism" \
    "meeting:jitsi" \
    "lb:caddy"; do
    svc="${appdef%%:*}"
    app="${appdef##*:}"
    ensure_app_dirs "$svc" "$app"
  done

  # Per-application initialization
  init_nextcloud
  init_caddy_certs
  init_redis
  init_rds

  # Fix permissions on mounted volumes
  fix_volume_permissions

  echo "=== Application initialization complete ==="
  echo "Customize per-application blocks in $PROJECT_ROOT/scripts/hc_app_init.sh"
}

main "${@:-}"
