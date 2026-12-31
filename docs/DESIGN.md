HomeCloud by PodMan
============================

## Infrastructure and components

- Fedora Server as base platform
- Use OS normal user only except get approval for special case. e.g. normal Linux user hcuser
- Podman rootless, daemonless and Quadlets with systemd-native management; Keep as much as inside quadlets files and podman native files, configurations keep in template to support deployment instance(s)
- PodMan Networks
  - net-lb public face
  - net-health for Health
  - net-database postgresql and mariadb
  - net-cloud for Nextcloud stack
  - net-admin for internal(private) admin tool, such as Kibana, Adminer
  - net-es For ElasticSearch
  - net-redis For Redis
  - net-monitor For monitoring stack, Prometheus, Grafana, Loki
  - net-vault For Vaultwarden
  - net-auth For Authentik
  - net-media for music(Navidrone), video(Jellyfin), gallery(Photoprism), books(Kavita)
  - net-wiki For wikijs
  - net-meeting For Jitsi
- Load balancer Pod with Caddy, load balancer with ZeroSSL certificate auto renew and use systemd socket activation feature to provide the listen on 80/443. 
  - service:lb
    - app:caddy
      - functions
        - config
        - certs
        - conf.d
        - www
  - subdomain
    - www
  - This pod is always running and host a static site
- Health health/uptime/whoami by traefik/whoami
  - service: health
    - app:whoami
      - functions
  - subdomain
    - health
  - health container serve as the /health endpoint and health.domain.com
  - this pod always running
- RDS Pod with PostgreSQL, MariaDB, Adminer(database UI admin)
  - service:rds
    - app:postgresql
      - functions
        - data
    - app:mariaDB
      - functions
        - data
    - subdomain
      - psql
      - mysql
- Admin
  - service:admin
    - app:adminer
      - functions
        - data
    - app:kibana
      - functions
        - data
    - subdomain
      - adminer
      - kibana
  - This pod can be accessed from local network only.
  - This pod is always running.
- Redis Pod with Redis as cache service
    - redis
    - Subdomain: redis
  This pod is always running.
- EK Pod for ElasticSearch and Kibana
    - elasticsearch
    - Subdomain: es
  This pod is always running.
- Cloud Pod for Nextcloud stack, reference to _https://github.com/nextcloud/all-in-one_(Nextcloud AIO is just a document reference for Cloud implementation)
    - nextcloud
    - nextcloud-cron
    - imaginary
    - whiteboard
    - talk
    - talk-record
    - Subdomain: cloud, talk, wb
  This pod is always running.
- Office
  Office DocumentServer from Euro-Office
    - euro-office
    - Subdomain: office
  This pod is always running.
- Monitoring Pod for Prometheus, Grafana, Loki
    - Loki
    - Grafana
    - Prometheus
    - Subdomain: prometheus, grafana, loki
  This pod is always running.
  For logging collection using Grafana Alloy(Log collection), cAdvisor(container metrics) and Node Exporter(Host/Node metrics)
- Media pod
    - navidrone
    - jellyfin
    - kavita
    - photoprism
    - Subdomain: music, video, gallery, books
  This pod is on-demand.
- Auth Pod service for Authentik, authentik-worker
    - authentik
    - authentik-worker
    - Subdomain: auth
  This pod is always running.
  The authentik-worker has to setup podman socket according to the document as we use rootless podman. Implement this with quadlets and configuration template.
- Vault Pod with vaultwarden. Use SQLite, the default database and easy to restore or recover. This Pod can be separate run with Load balancer only without any other Pods. 
    - vaultwarden
    - Subdomain: vault
  This pod is always running.
- Wiki Pod, this will be the wiki and documentation app
    - wikijs
    - Subdomain: wiki
  This pod is always running
- Meeting
    - jitsi
    - Subdomain: meeting
- Make the stack easy to add new pod(s) with mini steps
- Keep simple scripts to do initial deployment including credential initial and management, update deployment and backup / recovery deployment
- Shipping pod(container) logs, application logs(e.g. Nextcloud) to Grafana Loki. 
- Logs in Loki, the data retention is 4 weeks
- Application indexes data in ElasticSearch(e.g. Nextcloud), has no retention period
- Secret/password/credential use by services(e.g. Database, ElasticSearch and etc) will do init setup. Use systemd secrets management as local solution, without secrets in config files or scripts. We could include the init setup inside the deployment script, also to have the feature to add new secrets for new service for update script with an existed deployment.
- We will have APP_PATH, DATA_PATH, LOG_PATH as the three major locations for our deployment beside the standard systemd stocks.
    - APPS_PATH is the application data, including program, application configurations and runtime data. Each application has its own folder as mount point here.
    - LOGS_PATH - Each application has log mount point here.
    - DATA_PATH - Each application has at least one data mount point here.
    - APPS_PATH and LOG_PATH always use system disk or OS disk which is SSD and DATA_PATH is usually HDD for capacity and persistent concern.
    - Those three folders have same directories structure, <service>/<application>/<function>, services are lb, health and so forth, application is the application name in the service pod, then functions are config, data and so forth. 
- To be flexible, we support different data location for special application, this can be done through special setting for application level by different mount point
    - Nextcloud application has choice for data location. The default is in APP_PATH/cloud/nextcloud
- DNS and HTTPS certificates
    - Use subdomain based DNS and domain names
    - Use multiple SAN certificates by default
    - For develop and local test, use domain homecloud.local and self signed multiple SAN certificates
    - For production deployment, use zero-ssl multiple SAN certificates and auto renew
- Scripts
    - hc_init.sh to initial an instance(deployment)
    - hc_cred.sh to initial and update systemd-cred(s)
    - hc_update.sh to update and maint an existed instance(deployment)
    - hc_prepare.sh a simple script to help setup Fedora user and environment before deploy
    - hc_healthcheck.sh to do sanity check and generate report for an existed deployment
    - hc_database_dump.sh dump and backup database
- Use simple version check and control for deployment and release
- Backup scope, APPS_PATH, DATA_PATH and systemd stocks, PostgreSQL and MariaDB exports
- Recover policy, can be restore from DATA_PATH and RDS exports quickly and easy with backed the systemd stocks