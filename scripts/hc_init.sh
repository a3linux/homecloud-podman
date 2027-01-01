#!/usr/bin/env bash
# hc_init.sh - initial deployment of a HomeCloud instance
# Idempotent: safe to re-run; skips resources that already exist.
# Per AGENTS.md: normal OS user; root only with explicit approval.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/scripts/hc_config.sh"
load_release_tags

echo "=== HomeCloud Initial Deployment ==="
echo "User: $(id -un)  APPS_PATH=$APPS_PATH  LOGS_PATH=$LOGS_PATH  DATA_PATH=$DATA_PATH"

# ---------------------------------------------------------------------------
# 0. Prerequisites
# ---------------------------------------------------------------------------
echo "---[0] Prerequisites---"
command -v podman >/dev/null 2>&1 || { echo "ERROR: podman not found"; exit 1; }
if python3 -c "import quadlets" >/dev/null 2>&1; then
  echo "Quadlets library importable OK"
else
  echo "NOTE: quadlets library may not be importable in this shell."
fi

# ---------------------------------------------------------------------------
# 1. Directories (idempotent)
# ---------------------------------------------------------------------------
echo "---[1] Directories---"
mkdir -p "$APPS_PATH" "$LOGS_PATH" "$DATA_PATH" "$SYSTEMD_CONFIG_DIR"
# Ensure ownership for rootless Podman
chown -R "$(id -un):$(id -g)" "$APPS_PATH" "$LOGS_PATH" "$DATA_PATH" 2>/dev/null || true
echo "Directories ready."

# ---------------------------------------------------------------------------
# 2. Podman networks (idempotent: skip if exists)
# ---------------------------------------------------------------------------
echo "---[2] Podman networks---"
declare -A NET_DESCS=(
  ["net-lb"]="public face (Caddy)"
  ["net-health"]="health / uptime"
  ["net-database"]="postgresql and mariadb"
  ["net-cloud"]="nextcloud stack"
  ["net-admin"]="internal admin tools (Kibana, Adminer) - local only"
  ["net-es"]="elasticsearch"
  ["net-redis"]="redis"
  ["net-monitor"]="prometheus, grafana, loki"
  ["net-vault"]="vaultwarden"
  ["net-auth"]="authentik"
  ["net-media"]="music, video, gallery, books (on-demand)"
  ["net-wiki"]="wikijs"
  ["net-meeting"]="jitsi"
)
for netname in "${!NET_DESCS[@]}"; do
  if podman network exists "$netname" 2>/dev/null; then
    echo "  Network exists: $netname (${NET_DESCS[$netname]})"
  else
    echo "  Creating network: $netname (${NET_DESCS[$netname]})"
    podman network create "$netname"
  fi
done

# ---------------------------------------------------------------------------
# 3. systemd-credentials (secrets) - informational only
# ---------------------------------------------------------------------------
echo "---[3] systemd-credentials (secrets)---"
echo "Credentials are managed via systemd-credential; values are NOT stored in scripts."
echo "Run: hc_cred.sh init  then  hc_cred.sh add <service> <name>  for each service."
echo "Credentials dir: $HOME/.config/systemd/credentials"

# ---------------------------------------------------------------------------
# 4. Deploy Quadlets to systemd config dir (idempotent copy)
# ---------------------------------------------------------------------------
echo "---[4] Deploying Quadlets---"
for q in "$PROJECT_ROOT/quadlets/"*.container; do
  apply_image_pins "$q" "$SYSTEMD_CONFIG_DIR/$(basename "$q")"
done
for q in "$PROJECT_ROOT/quadlets/"*.socket; do
  cp "$q" "$SYSTEMD_CONFIG_DIR/$(basename "$q")"
done
N_CONT=$(ls -1 "$SYSTEMD_CONFIG_DIR/"*.container 2>/dev/null | wc -l)
N_SOCK=$(ls -1 "$SYSTEMD_CONFIG_DIR/"*.socket 2>/dev/null | wc -l)
echo "Quadlets deployed: $N_CONT containers, $N_SOCK sockets"

# ---------------------------------------------------------------------------
# 5. Enable and start always-running pods (idempotent)
# ---------------------------------------------------------------------------
echo "---[5] Enabling always-running pods---"
systemctl --user daemon-reload 2>/dev/null || true
# Always-running pods: required services must start; optional ones skip gracefully.
HC_REQUIRED_PODS=(lb rds redis ek)
HC_OPTIONAL_PODS=(health admin cloud office monitor auth vault wiki)
for pod in "${HC_REQUIRED_PODS[@]}" "${HC_OPTIONAL_PODS[@]}"; do
  unit="homecloud-${pod}.pod.container"
  if systemctl --user is-enabled "$unit" 2>/dev/null | grep -q enabled; then
    echo "  $pod already enabled"
    continue
  fi
  echo "  Enabling $pod"
  if ! systemctl --user enable --now "$unit"; then
    if [[ " ${HC_REQUIRED_PODS[*]} " =~ " ${pod} " ]]; then
      echo "ERROR: required service $pod failed to start. Aborting deployment."
      exit 1
    else
      echo "    (skip) $pod - optional service failed to start"
    fi
  fi
done
echo "Media (navidrone/jellyfin/kavita/photoprism) and meeting (jitsi) are on-demand - not auto-started."

# ---------------------------------------------------------------------------
# 6. Caddy socket activation
# ---------------------------------------------------------------------------
echo "---[6] Caddy socket activation---"
if systemctl --user is-enabled homecloud-lb-caddy.socket 2>/dev/null | grep -q enabled; then
  echo "  Caddy socket already enabled"
else
  echo "  Enabling Caddy socket (ports 80/443)"
  if ! systemctl --user enable --now homecloud-lb-caddy.socket; then
    echo "ERROR: Caddy socket (ports 80/443) failed to start. Aborting deployment."
    exit 1
  fi
fi
echo "Caddy socket activation: systemd listens on 80/443, passes fd to Caddy."

# ---------------------------------------------------------------------------
# 7. Verification
# ---------------------------------------------------------------------------
echo "---[7] Verification---"
echo "  Pods:"
podman pod ls --format '{{.Name}} {{.Status}}' 2>/dev/null || echo "    (podman pod ls unavailable)"
echo "  Running services:"
systemctl --user list-units --type=service --state=running 2>/dev/null | grep homecloud || echo "    (none or systemd --user unavailable)"
echo "  Networks:"
podman network ls 2>/dev/null || echo "    (unavailable)"

echo "=== Initial deployment complete ==="
echo "Next: configure DNS for $HC_DOMAIN, add credentials via hc_cred.sh, verify with hc_healthcheck.sh."
