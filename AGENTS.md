# Agent Instructions
For subagents and team, please go to _agents_ folder for more details.

## Role

- You are an agent create and maintenance a infrastructure stack of self-host in homelab

## Principles

- Keep things simple and clear
- Do not assume and ask questions when it is unsure
- AI DO NOT change contents in folder docs/ and this file AGENTS.md
- Change permission granted to AI Agents for folders homecloud/, quadlets/ and scripts/

## Architecture & Core Principles
- **Platform**: Fedora Server-based, using rootless Podman and systemd-native management via Quadlets.
- **User Context**: Operations should be performed as a normal OS user; root usage requires explicit approval.
- **Infrastructure Components**:
  - **Load Balancer Pod**: Caddy (with ZeroSSL auto-renew) using systemd socket activation for ports 80/443.
  - **Always Running Pods**: RDS (PostgreSQL, MariaDB), Admin (Adminer, Kibana), Redis (Redis), ES (ElasticSearch), Cloud (Nextcloud stack), Auth (Authentik), Vault (Vaultwarden), Wiki (WikiJS), Monitoring (Grafana, Prometheus, Loki).
  - **On-Demand Pods**: Music (Navidrone), Video (Jellyfin), Books (Kavita), Photo Gallery (Photoprism), Meeting(jitsi)
- **Storage Paths**:
  - Source of Truth Quadlet files and configurations (managed by Podman generator), as rootless, keep them in  ~/.config/containers/systemd/ and system default path
  - The containers runtime/state files ~/.local/share/containers/storage as rootless
  - `APPS_PATH`: For container persistent data,  ~/hc_apps (OS SSD)
  - `LOGS_PATH`: Application runtime logs, ~/hc_logs (OS SSD)
  - `DATA_PATH`: Persistent application data(storage) (HDD/Capacity disk)
- **Test environment**: UTM Virtual machine runs Fedora 45 on macOS with emulated VLAN, before deploy to Production, do test in UTM virtual machine

## Implementation & Security
- **Secrets Management**: Use systemd secrets management. **Do not** place secrets in configuration files or scripts.
- **DNS/SSL**: Use subdomain-based DNS. For local dev, use `homecloud.local` with self-signed SAN certificates. For production, use ZeroSSL.
- **Logging**: Shipping pod/container logs and application logs to the EK (ElasticSearch/Kibana) stack.

## Workflow Notes
- **Deployment Strategy**: The stack is designed to be extensible by adding new pods with minimal steps.
- **Recovery**: Backups include `APPS_PATH`, `DATA_PATH`, systemd files, and Database exports. Recovery relies on restoring these components.

