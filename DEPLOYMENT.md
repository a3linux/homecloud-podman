# HomeCloud by PodMan — Deployment Guide

This guide walks through deploying the HomeCloud self-hosted infrastructure stack.
The stack runs on Fedora Server with rootless Podman and systemd-native management via Quadlets.

> **Prerequisite:** Review `docs/DESIGN.md` and `AGENTS.md` before proceeding.

## Table of Contents
1. [Prerequisites](#1-prerequisites)
2. [Step 0 — Prepare the environment](#2-step-0---prepare-the-environment)
3. [Step 1 — Initial deployment](#3-step-1---initial-deployment)
4. [Step 2 — Configure DNS & certificates](#4-step-2---configure-dns--certificates)
5. [Step 3 — Add credentials for services](#5-step-3---add-credentials-for-services)
6. [Step 4 — Verify the deployment](#6-step-4---verify-the-deployment)
7. [Adding a new service to an existing deployment](#7-adding-a-new-service-to-an-existing-deployment)
8. [Backup & recovery](#8-backup--recovery)
9. [Healthcheck](#9-healthcheck)
10. [Notes & constraints](#10-notes--constraints)

---

## 1. Prerequisites

- A Fedora Server host (tested on Fedora 45 in the UTM virtual machine before production).
- A normal OS user (e.g. `hcuser`). All Podman/Quadlets operations run as this user — **never as root** unless explicitly approved.
- Podman installed (`podman --version`). systemd is the init system.
- Quadlets available. The Quadlets Python library must be importable (`python3 -c "import quadlets"`). The `quadlets` CLI is helpful but systemd unit files can be installed manually from `quadlets/`.

## 2. Step 0 — Prepare the environment

Run as the normal user:

```bash
cd /home/allen/Projects/homecloud-podman
bash scripts/hc_prepare.sh
```

What `hc_prepare.sh` does:
- Ensures base packages (podman, git, curl, wget).
- Initializes Podman rootless storage under `~/.local/share/containers/storage`.
- Creates the three storage paths:
  - `APPS_PATH=~/hc_apps` (application data/configs — OS SSD)
  - `LOGS_PATH=~/hc_logs` (runtime logs — OS SSD)
  - `DATA_PATH=~/hc_data` (persistent data — HDD capacity disk)
- Creates the systemd config dir `~/.config/containers/systemd`.
- Verifies Podman rootless works and that the Quadlets library imports.

> `APPS_PATH`, `LOGS_PATH` use the SSD; `DATA_PATH` is normally the HDD for capacity/persistence. Override via environment variables, e.g. `DATA_PATH=/mnt/hdd/hc_data`.

## 3. Step 1 — Initial deployment

```bash
bash scripts/hc_init.sh
```

What `hc_init.sh` does:
1. Checks Podman and Quadlets are present.
2. Creates all Podman networks defined in `quadlets/*.network.container` (net-lb, net-health, net-database, net-cloud, net-admin, net-es, net-redis, net-monitor, net-vault, net-auth, net-media, net-wiki, net-meeting).
3. Copies all Quadlets from `quadlets/` into `~/.config/containers/systemd/`.
4. Enables and starts the always-running pods via systemd `--user`:
   lb, health, rds, admin, redis, ek, cloud, office, monitor, auth, vault, wiki.
5. Enables the Caddy socket activation (`homecloud-lb-caddy.socket`) so systemd listens on ports 80/443 and passes the fd to Caddy.
6. Media (navidrone/jellyfin/kavita/photoprism) and meeting (jitsi) are **on-demand** — they are not auto-started.

> Secrets: `hc_init.sh` does **not** store passwords. Credentials are managed through systemd-credentials (`hc_cred.sh`). Each service that needs a password (databases, Elasticsearch, Nextcloud, Vaultwarden, etc.) must have its credential added before it can start successfully.

## 4. Step 2 — Configure DNS & certificates

- **Development / local test:** use domain `homecloud.local` with self-signed SAN certificates (multiple SANs by default).
- **Production:** use subdomain-based DNS (e.g. `lb.homecloud.tld`, `cloud.homecloud.tld`, ...) and ZeroSSL multiple-SAN certificates with auto-renew via Caddy.
- Point each subdomain A/AAAA record at the host running the LB pod.
- Caddy reads its config/certs from `APPS_PATH/lb/caddy/{config,certs,conf.d,www}`.

## 5. Step 3 — Add credentials for services

```bash
# Initialize the credentials directory
bash scripts/hc_cred.sh init

# Add a credential for a service (you are prompted for the value; it is NOT stored in any file)
bash scripts/hc_cred.sh add rds postgresql_password
bash scripts/hc_cred.sh add rds mariadb_password
bash scripts/hc_cred.sh add ek elasticsearch_password
bash scripts/hc_cred.sh add cloud nextcloud_admin_password
bash scripts/hc_cred.sh add vault vaultwarden_token
bash scripts/hc_cred.sh add auth authentik_password
bash scripts/hc_cred.sh add wiki wikijs_password
```

Credentials are stored via **systemd-credential** (under `~/.config/systemd/credentials`). Wire them into a service Quadlet with `systemd-credential=` or `EnvironmentFile`. Never place secrets in config files or scripts.

## 6. Step 4 — Verify the deployment

```bash
bash scripts/hc_healthcheck.sh
```

This generates a report (`~/hc_healthcheck_report_*.txt`) with:
- Podman networks
- Deployed Quadlets
- Running systemd --user services
- Podman pod status
- Storage paths
- Credentials

Manually confirm:
- `podman pod ls` shows all pods.
- `systemctl --user list-units` shows homecloud services active.
- Caddy socket activation is listening on 80/443.
- DNS resolves each subdomain and HTTPS serves the expected site.

## 7. Adding a new service to an existing deployment

The stack is designed to be extended with minimal steps. To add a new service (container) to an existing pod:

```bash
# 1. Create the container Quadlet in quadlets/ following an existing template
# 2. Add it via the update script
bash scripts/hc_update.sh add-service <pod> <container> <image>

# Example: add a new container 'foo' to the media pod
bash scripts/hc_update.sh add-service homecloud-media foo docker.io/library/foo:latest
```

Then:
- Add any credentials the new service needs: `bash scripts/hc_cred.sh add <pod> <credential_name>`.
- Reload systemd and enable the new service:
  ```bash
  systemctl --user daemon-reload
  systemctl --user enable --now homecloud-<container>.service.container
  ```

`hc_update.sh sync` re-copies all Quadlets into the systemd dir and reloads systemd.

## 8. Backup & recovery

**Backup scope** (per DESIGN.md):
- `APPS_PATH` (`~/hc_apps`)
- `DATA_PATH` (`~/hc_data`)
- systemd stocks (`~/.config/containers/systemd/`)
- PostgreSQL and MariaDB exports

```bash
# Dump databases
bash scripts/hc_database_dump.sh
```

**Recovery:** restore `DATA_PATH`, `APPS_PATH`, the systemd stocks, and the RDS exports. Quadlets are regenerable from the project repo.

## 9. Healthcheck

Run `bash scripts/hc_healthcheck.sh` periodically (or after any change) to generate a sanity report. Review the report for missing pods, networks, or credentials.

## 10. Notes & constraints

- **On-demand pods** (media, meeting) are not auto-started. Start them manually when needed:
  ```bash
  systemctl --user start homecloud-media.pod.container
  ```
- **Caddy socket activation:** systemd owns ports 80/443; Caddy is launched on demand via socket passing. Do not also publish those ports in the container.
- **Rootless Podman:** the authentik-worker requires the podman socket exposed per the rootless-Podman document; this is handled via Quadlets/configuration template.
- **Version control:** use simple version checks for deployment/release. The repo is git-based; tag releases as needed.
- **Test before production:** validate in the UTM virtual machine (Fedora 45, emulated VLAN) before deploying to production.

---

## Quick reference

| Script | Purpose |
|---|---|
| `hc_prepare.sh` | Prepare Fedora user & environment |
| `hc_init.sh` | Initial deployment (networks, Quadlets, pods) |
| `hc_cred.sh` | systemd-credentials (secrets) init/add/list/remove |
| `hc_update.sh` | Maintain deployment; `add-service` for new services |
| `hc_healthcheck.sh` | Sanity check + report |
| `hc_database_dump.sh` | PostgreSQL/MariaDB exports |

All paths, networks, pods, and services are defined in `docs/DESIGN.md`. The Quadlets source of truth lives in `quadlets/` and is installed to `~/.config/containers/systemd/`.
