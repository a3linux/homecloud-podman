#!/usr/bin/env bash
# hc_prepare.sh - setup Fedora user and environment before deploy
# Per AGENTS.md: operations as normal OS user; root only with explicit approval.
set -euo pipefail

# Load shared config
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck disable=1091
source "$PROJECT_ROOT/scripts/hc_config.sh"
load_release_tags
verify_release_images

echo "=== HomeCloud Environment Preparation ==="
echo "User: $(id -un) (UID $(id -u))"
echo "Project root: $PROJECT_ROOT"

# 1. Ensure required base packages
echo "---[1] Ensuring base packages---"
if command -v dnf >/dev/null 2>&1; then
  sudo dnf install -y podman podman-docker-compose git curl wget
elif command -v apt >/dev/null 2>&1; then
  sudo apt update && sudo apt install -y podman git curl wget
fi

# 2. Ensure Podman rootless storage is initialized
echo "---[2] Podman rootless storage---"
podman info --storage >/dev/null 2>&1 || podman storage --help >/dev/null 2>&1 || true
echo "Storage: $CONTAINERS_STORAGE_DIR"
mkdir -p "$CONTAINERS_STORAGE_DIR"

# 3. Create application/data/log directories
echo "---[3] Creating storage directories---"
mkdir -p "$APPS_PATH" "$LOGS_PATH" "$DATA_PATH"
mkdir -p "$SYSTEMD_CONFIG_DIR"
echo "APPS_PATH=$APPS_PATH LOGS_PATH=$LOGS_PATH DATA_PATH=$DATA_PATH"

# 4. Verify Podman rootless works - test the host directly, then a pinned container.
echo "---[4] Podman rootless check---"
podman info --format json >/dev/null 2>&1 && echo "Podman host OK" || { echo "ERROR: podman info failed"; exit 1; }
podman run --rm docker.io/library/alpine:3.21 /bin/sh -c 'echo container-ok' >/dev/null 2>&1 && echo "Podman rootless container OK" || { echo "ERROR: rootless container run failed"; exit 1; }

# 5. Quadlets check
echo "---[5] Quadlets check---"
if python3 -c "import quadlets" 2>/dev/null; then
  echo "Quadlets library importable OK"
else
  echo "WARNING: quadlets library not importable. Install via pip in UTM/test env before deploy."
fi

echo "=== Environment preparation complete ==="
echo "Next: review docs/DESIGN.md, then run hc_init.sh for initial deployment."
