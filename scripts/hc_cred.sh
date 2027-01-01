#!/usr/bin/env bash
# hc_cred.sh - initialize and manage systemd-credentials (secrets management)
# Per AGENTS.md: secrets via systemd secrets management; NO secrets in config files or scripts.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/scripts/hc_config.sh"

SYSTEMD_CREDS_DIR="${SYSTEMD_CREDS_DIR:-$HOME/.config/systemd/credentials}"

usage() {
  echo "Usage: hc_cred.sh <init|add|list|remove> [service] [credential_name]"
  echo ""
  echo "  init        - initialize systemd-credentials directory for all services"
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
  echo "Referenced in Quadlets via Environment=..._FILE=/run/container-credentials/<name>"
}

cmd="${1:-}"
svc="${2:-}"
name="${3:-}"

case "$cmd" in
  init)
    echo "=== Initializing systemd-credentials ==="
    mkdir -p "$SYSTEMD_CREDS_DIR"
    echo "Credentials dir: $SYSTEMD_CREDS_DIR"
    echo "Done. Add credentials with: hc_cred.sh add <service> <name>"
    ;;
  add)
    if [[ -z "$svc" || -z "$name" ]]; then
      echo "ERROR: service and credential name required"
      usage
      exit 1
    fi
    local cred_dir="$SYSTEMD_CREDS_DIR/$svc"
    mkdir -p "$cred_dir"
    local cred_file="$cred_dir/$name"
    echo "=== Adding credential: $svc/$name ==="
    read -s -p "Enter value for $svc/$name: " val
    echo
    echo -n "$val" > "$cred_file"
    chmod 600 "$cred_file"
    echo "Credential $svc/$name stored in $cred_file"
    echo "Wire the credential into the service Quadlet via:"
    echo "  Environment=\${name^^}_FILE=/run/container-credentials/${name}"
    echo "The container reads the value from the credential file at runtime."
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
    local cred_file="$SYSTEMD_CREDS_DIR/$svc/$name"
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
