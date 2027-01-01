# HomeCloud shared configuration
# Source of truth for paths and environment

# OS user (normal user, not root)
HC_USER="${HC_USER:-hcuser}"

# Storage paths (per AGENTS.md / docs/DESIGN.md)
# APPS_PATH: application persistent data (program, configs, runtime) - OS SSD
APPS_PATH="${APPS_PATH:-$HOME/hc_apps}"
# LOGS_PATH: application runtime logs - OS SSD
LOGS_PATH="${LOGS_PATH:-$HOME/hc_logs}"
# DATA_PATH: persistent application data/storage - HDD capacity disk
DATA_PATH="${DATA_PATH:-$HOME/hc_data}"

# Podman rootless storage
CONTAINERS_STORAGE_DIR="${CONTAINERS_STORAGE_DIR:-$HOME/.local/share/containers/storage}"

# Systemd unit files (Quadlets) source of truth
SYSTEMD_CONFIG_DIR="${SYSTEMD_CONFIG_DIR:-$HOME/.config/containers/systemd}"

# Domain / DNS
HC_DOMAIN="${HC_DOMAIN:-homecloud.local}"

# Podman networks (per docs/DESIGN.md)
HC_NETWORKS=(
  "net-lb:public face"
  "net-health:health"
  "net-database:postgresql and mariadb"
  "net-cloud:nextcloud stack"
  "net-admin:internal admin tools (Kibana, Adminer)"
  "net-es:elasticsearch"
  "net-redis:redis"
  "net-monitor:prometheus, grafana, loki"
  "net-vault:vaultwarden"
  "net-auth:authentik"
  "net-media:music, video, gallery, books"
  "net-wiki:wikijs"
  "net-meeting:jitsi"
)

# Pod list (always-running / on-demand)
HC_ALWAYS_PODS=(lb health rds admin redis ek cloud office monitor auth vault wiki)
HC_ONDEMAND_PODS=(media)
HC_MEETING_PODS=(meeting)

echo "HomeCloud config loaded. APPS_PATH=$APPS_PATH LOGS_PATH=$LOGS_PATH DATA_PATH=$DATA_PATH"

# ---------------------------------------------------------------------------
# Release image pins (central version manifest)
# release-tags.txt maps logical service -> IMAGE:TAG.
# load_release_tags reads it and exports HC_TAG_<SERVICE>=IMAGE:TAG variables.
# apply_image_pins substitutes pinned images into Quadlet files at deploy time.
# ---------------------------------------------------------------------------
RELEASE_TAGS_FILE="${RELEASE_TAGS_FILE:-$PROJECT_ROOT/release-tags.txt}"

load_release_tags() {
  if [[ ! -f "$RELEASE_TAGS_FILE" ]]; then
    echo "ERROR: release tags file not found: $RELEASE_TAGS_FILE"
    return 1
  fi
  while IFS='=' read -r svc image; do
    # Skip comments and blank lines
    [[ -z "$svc" || "$svc" == \#* ]] && continue
    [[ -z "$image" ]] && continue
    # Export as HC_TAG_<SERVICE>=IMAGE:TAG
    export "HC_TAG_${svc}=${image}"
  done < "$RELEASE_TAGS_FILE"
  echo "Loaded release tags from $RELEASE_TAGS_FILE"
}

# Apply pinned images to Quadlet files: replace Image=...:latest with the
# pinned version based on the image repository name.
apply_image_pins() {
  local src="$1" dst="$2"
  [[ -f "$src" ]] || return 0
  local tmp
  tmp="$(mktemp)"
  cp "$src" "$tmp"
  while IFS='=' read -r svc image; do
    [[ -z "$svc" || "$svc" == \#* || -z "$image" ]] && continue
    repo="${image#docker.io/library/}"
    repo="${repo%%:*}"
    tag="${image##*:}"
    sed -i "s#Image=docker.io/library/${repo}:latest#Image=docker.io/library/${repo}:${tag}#g" "$tmp"
  done < "$RELEASE_TAGS_FILE"
  cp "$tmp" "$dst"
  rm -f "$tmp"
}
