#!/usr/bin/env bash
# hc_update.sh - update and maintain an existing HomeCloud deployment
# Handles: adding a new service with new credentials, updating deployment.
# Per AGENTS.md: secrets via systemd-credential; NO secrets in scripts.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/scripts/hc_config.sh"
load_release_tags

cmd="${1:-}"

usage() {
  echo "Usage: hc_update.sh <add-service|sync|credentials|healthcheck>"
  echo ""
  echo "  add-service <pod> <container> <image>"
  echo "                                     - add a new service (container) to an existing pod"
  echo "  sync                                     - sync Quadlets from project to systemd dir and reload"
  echo "  credentials                              - prompt to add new credentials for a service via hc_cred.sh"
  echo "  healthcheck                              - run hc_healthcheck.sh"
  echo ""
  echo "Examples:"
  echo "  hc_update.sh add-service homecloud-media newservice docker.io/library/foo:latest"
  echo "  hc_update.sh sync"
  echo "  hc_update.sh credentials"
  echo ""
  echo "Note: The container Quadlet must exist in quadlets/ before running add-service."
  echo "Create it first following the existing container template."
}

case "$cmd" in
  add-service)
    pod="${2:-}"
    container="${3:-}"
    if [[ -z "$pod" || -z "$container" ]]; then
      echo "ERROR: pod and container required"; usage; exit 1
    fi
    # Resolve image from release tags by service name
    image_var="HC_TAG_${container^^}"
    image="${!image_var}"
    if [[ -z "$image" ]]; then
      echo "ERROR: no release tag for service '$container'. Add it to release-tags.txt."
      exit 1
    fi
    echo "=== Adding service $container to pod $pod (image: $image) ==="
    # The container Quadlet should already exist in project quadlets/
    quadlet_file="$PROJECT_ROOT/quadlets/homecloud-${container}.service.container"
    if [[ ! -f "$quadlet_file" ]]; then
      echo "ERROR: Quadlet not found: $quadlet_file"
      echo "Create it first in quadlets/ following the existing container template."
      echo "Then run: hc_update.sh sync  to deploy it."
      exit 1
    fi
    # Deploy the Quadlet with pinned image
    apply_image_pins "$quadlet_file" "$SYSTEMD_CONFIG_DIR/$(basename "$quadlet_file")"
    echo "Deployed $quadlet_file to $SYSTEMD_CONFIG_DIR/"
    echo "NOTE: add credentials for $container via: hc_cred.sh add $pod ${container%%.*}"
    echo "Then reload and start: systemctl --user daemon-reload && systemctl --user enable --now homecloud-${container}.service.container"
    ;;
  sync)
    echo "=== Syncing Quadlets to systemd dir ==="
    for q in "$PROJECT_ROOT/quadlets/"*.container; do
      apply_image_pins "$q" "$SYSTEMD_CONFIG_DIR/$(basename "$q")"
    done
    for q in "$PROJECT_ROOT/quadlets/"*.socket; do
      cp "$q" "$SYSTEMD_CONFIG_DIR/$(basename "$q")"
    done
    systemctl --user daemon-reload
    echo "Synced. Reloaded systemd."
    ;;
  credentials)
    echo "=== Managing credentials for new service ==="
    echo "Run: hc_cred.sh init  (if not already)"
    echo "Then: hc_cred.sh add <service> <name>  for each new credential"
    echo "Credentials are systemd-credential managed; never stored in scripts/configs."
    ;;
  healthcheck)
    "$PROJECT_ROOT/scripts/hc_healthcheck.sh"
    ;;
  *)
    usage
    ;;
esac
