#!/usr/bin/env bash
# hc_cred.sh - initialize and manage systemd-credentials (secrets management)
# Per AGENTS.md: secrets via systemd-credentials; NO secrets in config files or scripts.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/scripts/hc_config.sh"

SYSTEMD_CREDS_DIR="${SYSTEMD_CREDS_DIR:-$HOME/.config/systemd/credentials}"

# Services that expect credentials, mapped to the credential names their Quadlets use.
declare -a CRED_SERVICES=(
  "rds:postgresql_password"
  "rds:postgresql_db"
  "rds:mariadb_password"
  "cloud:nextcloud_admin_password"
  "cloud:nextcloud_db_password"
  "ek:elasticsearch_password"
  "auth:authentik_password"
  "vault:vaultwarden_password"
  "wiki:wikijs_password"
)

usage() {
  echo "Usage: hc_cred.sh <init|add|list|remove> [service] [credential_name]"
  echo ""
  echo "  init        - initialize systemd-credentials directories for all services"
  echo "  add <svc> <name> - add a new credential for a service (prompts for value)"
  echo "  list        - list existing credentials"
  echo "  remove <svc> <name> - remove a credential"
  echo ""
  echo "Examples:"
  echo "  hc_cred.sh init"
  echo "  hc_cred.sh add rds postgresql_password"
  echo "  hc_cred.sh add vault vaultwarden_token"
  echo ""
  echo "Credentials are stored as files in \$SYSTEMD_CREDS_DIR/<service>/<name>"
  echo "and are made available to containers via systemd-credential."
  echo "Referenced Quadlets use Environment=..._FILE=/run/container-credentials/<name>."
}

cmd="${1:-}"
svc="${2:-}"
name="${3:-}"

# Validate a service/credential name: lowercase, digits, dash, underscore only.
valid_name() {
  [[ "$1" =~ ^[a-z0-9_-]+$ ]]
}

case "$cmd" in
  init)
    echo "=== Initializing systemd-credentials ==="
    mkdir -p "$SYSTEMD_CREDS_DIR"
    # Create per-service directories expected by the Quadlets.
    for entry in "${CRED_SERVICES[@]}"; do
      s="${entry%%:*}"
      mkdir -p "$SYSTEMD_CREDS_DIR/$s"
    done
    echo "Credentials dir: $SYSTEMD_CREDS_DIR"
    echo "Service directories created for: $(printf '%s ' "${CRED_SERVICES[@]%%:*}" | tr ' ' '\n' | sort -u | tr '\n' ' ')"
    echo ""
    echo "Next: add each credential, e.g.:"
    echo "  hc_cred.sh add rds postgresql_password"
    echo "Then the Quadlets already reference them via systemd-credential + Environment _FILE."
    ;;
  add)
    if [[ -z "$svc" || -z "$name" ]]; then
      echo "ERROR: service and credential name required"
      usage
      exit 1
    fi
    if ! valid_name "$svc"; then
      echo "ERROR: invalid service name '$svc' (use lowercase, digits, dash, underscore)"
      exit 1
    fi
    if ! valid_name "$name"; then
      echo "ERROR: invalid credential name '$name' (use lowercase, digits, dash, underscore)"
      exit 1
    fi
    cred_dir="$SYSTEMD_CREDS_DIR/$svc"
    mkdir -p "$cred_dir"
    cred_file="$cred_dir/$name"
    if [[ -f "$cred_file" ]]; then
      echo "ERROR: credential $svc/$name already exists. Use remove first if you intend to replace it."
      exit 1
    fi
    echo "=== Adding credential: $svc/$name ==="
    read -s -p "Enter value for $svc/$name: " val
    echo
    # Write to a secure temp file then move into place (avoids leaving wide-open perms briefly).
    tmp_file="$(mktemp "${cred_dir}/.${name}.XXXXXX")"
    chmod 600 "$tmp_file"
    printf '%s' "$val" > "$tmp_file"
    mv "$tmp_file" "$cred_file"
    chmod 600 "$cred_file"
    echo "Credential $svc/$name stored in $cred_file"
    echo "The Quadlet for this service reads it via:"
    echo "  systemd-credential=${name^^}=$cred_file"
    echo "  Environment=${name^^}_FILE=/run/container-credentials/${name}"
    echo "Confirm the referencing Quadlet exists under $SYSTEMD_CONFIG_DIR before starting the service."
    ;;
  list)
    echo "=== Existing credentials ==="
    find "$SYSTEMD_CREDS_DIR" -type f 2>/dev/null | sort || echo "(none)"
    ;;
  remove)
    if [[ -z "$svc" || -z "$name" ]]; then
      echo "ERROR: service and credential name required"
      usage
      exit 1
    fi
    if ! valid_name "$svc" || ! valid_name "$name"; then
      echo "ERROR: invalid service or credential name"
      exit 1
    fi
    cred_file="$SYSTEMD_CREDS_DIR/$svc/$name"
    if [[ -f "$cred_file" ]]; then
      rm "$cred_file"
      echo "Removed credential $svc/$name"
    else
      echo "Credential $svc/$name not found"
    fi
    ;;
  *)
    usage
    ;;
esac
