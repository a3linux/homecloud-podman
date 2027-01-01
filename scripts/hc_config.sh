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
