# HomeCloud — Phase 0–2 Implementation Specification

**Infrastructure Foundation MVP:**
Fedora + Rootless Podman + Quadlets + Caddy (socket activation) + PostgreSQL + Redis + one test application.

**Goal:** Prove reboot, failure, and recovery reliability before deploying the full application stack.

> AGENTS.md boundary: implementation files live in `homecloud/`, `quadlets/`, `scripts/`.
> `docs/` and `AGENTS.md` are read-only for AI agents.

---

## Phase 0 — Host Preparation

### 0.1 Create the HomeCloud user
```bash
# Run as root or sudo
useradd -m -s /bin/bash hcuser
passwd hcuser
# Allow hcuser to use Podman (rootless is default)
# Ensure subuid/subgid ranges exist
```

### 0.2 Install tooling
```bash
# On the Fedora host
sudo dnf install -y podman git curl wget openssl
# Quadlets (Python library) — install via pip in the UTM/test env
python3 -m pip install quadlets  # or ensure importable
```

### 0.3 Verify rootless Podman
```bash
# As hcuser
podman info --storage
podman run --rm alpine podman info --storage
```

---

## Phase 1 — Storage & Network Foundation

### 1.1 Directory structure (per DESIGN.md)
```
APPS_PATH   = ~/hc_apps        # SSD — app config + runtime
LOGS_PATH   = ~/hc_logs        # SSD — application logs
DATA_PATH   = ~/hc_data        # HDD — persistent data
SYSTEMD_DIR = ~/.config/containers/systemd  # Quadlets source of truth
```

Directory convention: `<service>/<application>/<function>`
- `config` — application configuration files (bind-mounted)
- `data` — runtime/persistent data
- Logs go to `LOGS_PATH/<service>/<application>`

### 1.2 Podman networks (foundation)
Create these first — they are the foundation all pods attach to:
- `net-lb` — public face (Caddy)
- `net-database` — PostgreSQL, MariaDB
- `net-redis` — Redis

All other networks (net-cloud, net-admin, net-es, net-monitor, net-vault, net-auth, net-media, net-wiki, net-meeting, net-health) are created as needed.

### 1.3 Storage preparation
```bash
mkdir -p "$APPS_PATH" "$LOGS_PATH" "$DATA_PATH" "$SYSTEMD_DIR"
# Ensure ownership matches the Podman user
chown -R $(id -un):$(id -g) "$APPS_PATH" "$LOGS_PATH" "$DATA_PATH"
```

---

## Phase 2 — Core Infrastructure MVP

### 2.1 Caddy Load Balancer (socket activation)

**Quadlet:** `quadlets/homecloud-lb-caddy.socket`
```ini
[Socket]
ListenStream=0.0.0.0:80
ListenStream=0.0.0.0:443
BindFree=yes
SocketPasses=homecloud-lb-caddy.service
[Install]
WantedBy=sockets.target
```

**Quadlet:** `quadlets/homecloud-lb-caddy.service.container`
- Image: `docker.io/library/caddy:latest`
- Mounts: `APPS_PATH/lb/caddy/config:/etc/caddy`, `LOGS_PATH/lb/caddy:/var/log/caddy`
- systemd owns ports 80/443; Caddy is launched on socket activation.

**Caddyfile** (`homecloud/lb/caddy/config/Caddyfile.template`):
- Dev: self-signed SAN for `homecloud.local`
- Prod: ZeroSSL auto-renew (set `email`)

### 2.2 PostgreSQL (foundation database)
**Quadlet:** `quadlets/homecloud-rds-podgresql.service.container`
- Image: `docker.io/library/postgres:latest`
- Pod: `homecloud-rds`, Network: `net-database`
- Volume: `APPS_PATH/rds/postgresql/data:/var/lib/postgresql/data`
- Credentials via systemd-credential (`POSTGRES_PASSWORD`, `POSTGRES_DB`)

### 2.3 Redis (foundation cache)
**Quadlet:** `quadlets/homecloud-redis-container.service.container`
- Image: `docker.io/library/redis:latest`
- Pod: `homecloud-redis`, Network: `net-redis`
- Volume: `APPS_PATH/redis/data:/data`

### 2.4 One test application
Pick a simple stateless app (e.g. `traefik/whoami` for health, or a lightweight app) to validate the full Caddy → Podman → container path.

### 2.5 Deployment flow (idempotent)
```bash
bash scripts/hc_prepare.sh     # host + storage
bash scripts/hc_init.sh        # networks + Quadlets + start core pods
bash scripts/hc_cred.sh add rds postgresql_password
bash scripts/hc_cred.sh add redis ...
bash scripts/hc_healthcheck.sh # verify
```

### 2.6 Acceptance tests (UTM Fedora VM)
1. **Reboot test:** `reboot` host; verify all pods auto-start via systemd.
2. **Failure test:** `podman stop <postgres>`; verify restart policy recovers it.
3. **Backup/restore:** `bash scripts/hc_database_dump.sh`; verify export; simulate restore.
4. **TLS test:** Verify Caddy serves HTTPS on 443 with the dev SAN cert.
5. **DNS test:** Verify `health.homecloud.local` resolves and proxies to whoami.

---

## Phase 2 Completion Criteria (MVP Definition of Done)

| # | Requirement |
|---|---|
| 1 | Rootless Podman works after host reboot |
| 2 | Quadlets load and start via systemd --user |
| 3 | SELinux remains enforcing |
| 4 | Storage mounts validated (APPS/LOGS/DATA accessible) |
| 5 | Caddy serves all configured apps on 80/443 |
| 6 | Database services isolated on net-database |
| 7 | No secrets committed to Git |
| 8 | No unintended public database ports |
| 9 | TLS works (dev SAN; ZeroSSL tested separately) |
|10 | Health checks detect failures |
|11 | Automated backups run successfully |
|12 | Database restoration is verified |
|13 | Full disaster recovery succeeds |
|14 | Deployment scripts are idempotent |
|15 | Logs accessible without Elasticsearch |
|16 | Monitoring dashboards work |
|17 | Application upgrade procedures documented |

---

## Phase 2 → Phase 3 (Application Stack)

Once the MVP passes all acceptance tests, the remaining applications (Nextcloud, Authentik, Vaultwarden, WikiJS, media, etc.) become repeatable deployment tasks following the same Quadlet + network + credential pattern.

---

## ZeroSSL Note (tested independently)

ZeroSSL integration must be validated separately from the dev certificate path:
- DNS challenge (Caddy DNS provider) for issuance
- Renewal permissions (Caddy runs as the Podman user)
- Credential delivery (ZeroSSL API key via systemd-credential, never in Caddyfile)

This is intentionally deferred to Phase 3 after the foundation is stable.

