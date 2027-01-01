# HomeCloud — Application Configuration & Initialization

This document explains how to handle per-application customized configurations,
initial setup, and optimizations so they persist across deployments and running
instances. It covers the three layers: application config files, one-time
initialization, and permanent Quadlet customizations.

> Per AGENTS.md: keep things simple and clear; do not place secrets in
> configuration files or scripts (use systemd-credentials).

---

## 1. Where application configuration lives

Per `docs/DESIGN.md`, the three storage paths use the structure:

```
<service>/<application>/<function>
```

Example for Nextcloud:

```
APPS_PATH/cloud/nextcloud/config        # Nextcloud config.php etc.
APPS_PATH/cloud/nextcloud/data          # Nextcloud data dir
LOGS_PATH/cloud/nextcloud               # Nextcloud logs
DATA_PATH/cloud/nextcloud               # (optional) alternate data location
```

Each container Quadlet mounts these folders. To customize an application:

1. Edit the files under `APPS_PATH/<service>/<application>/config/`.
2. Restart the container so the mount is re-read:
   ```bash
   systemctl --user restart homecloud-<app>.service.container
   ```

Because the config is a bind-mount from the host, changes are picked up on
restart without editing the container image.

---

## 2. One-time initial setup & optimizations

Some applications need a one-time initialization (database schema creation,
directory permission fixes, first-run wizards) that should run once and persist.

### Recommended approach: post-deploy initialization script

The cleanest way that persists across redeploys is to keep a small
initialization script in the project and run it after `hc_init.sh`:

```
scripts/
  hc_init.sh            # deploys networks, Quadlets, starts pods
  hc_update.sh          # syncs Quadlets, add-service
  hc_app_init.sh        # NEW: per-application one-time initialization
```

`hc_app_init.sh` runs idempotent setup for each application:

- Create required directories with correct ownership.
- Run one-time DB schema/init commands (via `podman exec` into the container).
- Generate self-signed SAN certificates for dev (`homecloud.local`).
- Apply permission fixes on mounted volumes.

It is idempotent, so re-running it after a redeploy is safe.

### Alternative: container entrypoint override

For applications whose official image runs an init on first start, you can
override the entrypoint in the Quadlet to run setup, then start the real
process. Keep this minimal and document it in the Quadlet comment.

---

## 3. Permanent customizations to a running instance

To make a configuration change permanent (survives recreation/redeploy):

1. **Application config files**: edit under `APPS_PATH/.../config` and restart.
   The bind-mount means the host file IS the container config.

2. **Quadlet/resource changes** (ports, volumes, environment, image):
   - Edit the Quadlet in `quadlets/`.
   - Re-deploy: `bash scripts/hc_update.sh sync` then restart the service:
     ```bash
     systemctl --user daemon-reload
     systemctl --user restart homecloud-<svc>-<app>.service.container
     ```

3. **Secrets/credentials**: add via
   ```bash
   bash scripts/hc_cred.sh add <service> <name>
   ```
   then reference the credential in the Quadlet via
   `systemd-credential=` or `EnvironmentFile`. Restart the service.

4. **Caddy reverse-proxy routes**: edit
   `homecloud/lb/caddy/conf.d/<NN>-<service>.conf.template`, then
   `systemctl --user restart homecloud-lb-caddy.service.container`.

---

## 4. Application initialization hook (hc_app_init.sh)

Below is a reference implementation. It is intentionally generic; add
application-specific blocks as needed. Run it after `hc_init.sh` and after
any redeploy that touches an application.

```bash
#!/usr/bin/env bash
# hc_app_init.sh - per-application one-time initialization
set -euo pipefail
source scripts/hc_config.sh

log() { echo "[hc_app_init] $*"; }

# Nextcloud: ensure data dir exists and is writable
log "Nextcloud: preparing data dir"
mkdir -p "$APPS_PATH/cloud/nextcloud/config" \
         "$DATA_PATH/cloud/nextcloud/data" \
         "$LOGS_PATH/cloud/nextcloud"
chmod 755 "$DATA_PATH/cloud/nextcloud/data"

# Redis: no init needed (single-process)

# RDS: databases are initialized on first container start via
# official image defaults; credentials come from systemd-credential.

# Caddy dev certificates (homecloud.local SAN)
if [[ ! -f "$APPS_PATH/lb/caddy/certs/homecloud.local.crt" ]]; then
  log "Caddy: generating dev SAN certificate"
  # ... generate cert via Caddy or openssl ...
fi

log "Application initialization complete"
```

Add per-application blocks as your deployment requires. The script is
idempotent and safe to re-run.

---

## 5. How to add a new service with custom config (minimal steps)

Per the extensibility principle, adding a new service is:

1. Create the container Quadlet in `quadlets/` (copy an existing template).
2. Add its mount points under `APPS_PATH/<svc>/<app>/{config,data}`.
3. Add its reverse-proxy route in
   `homecloud/lb/caddy/conf.d/<NN>-<service>.conf.template`.
4. Add any credentials via `hc_cred.sh add <svc> <name>`.
5. Run `hc_update.sh sync` and enable the service.

---

## 6. Summary of persistence

| What to customize | Where it lives | Survives redeploy? |
|---|---|---|
| App config files | `APPS_PATH/<svc>/<app>/config` | Yes (bind-mount) |
| Persistent data | `DATA_PATH/...` or `APPS_PATH/.../data` | Yes |
| Logs | `LOGS_PATH/<svc>/<app>` | Yes |
| Quadlet (resources) | `quadlets/` + `~/.config/containers/systemd/` | Yes (re-deploy) |
| Credentials | `systemd-credential` | Yes |
| Caddy routes | `homecloud/lb/caddy/conf.d/` | Yes (restart Caddy) |
| One-time init | `scripts/hc_app_init.sh` (run post-deploy) | Re-run after redeploy |

---

## 7. Constraints & reminders

- **No secrets in files**: credentials never go in config files, scripts, or
  container images. Use `hc_cred.sh` + systemd-credential.
- **Rootless**: all file operations are as the normal user; ensure mounted
  directories are owned by the user so Podman can read/write them.
- **Immutable images**: do not commit changes into container images; customize
  via mounts and environment instead.
- **Test first**: validate configuration changes in the UTM Fedora 45 VM
  before production.

