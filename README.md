# Proxmox Scripts

A small collection of independent LXC application installers. No fork of the full Community Scripts repository is required. The shared LXC creation engine is provided by [community-scripts/core](https://github.com/community-scripts/core). The launcher retrieves this project's own application installer.

## Bambuddy (experimental)

Native Debian 13 LXC, 2 vCPU, 4 GB RAM, 20 GB disk (adjust in Advanced Settings). Latest non-prerelease GitHub release is selected at installation time. Bambuddy runs as a dedicated service account with a writable Git checkout and Python venv including pip, to support the upstream Web UI updater. App data lives under `/opt/bambuddy/data`. No Docker, no migration of an existing installation.

On the Proxmox host, review the script before running:

```bash
curl -fsSL https://raw.githubusercontent.com/outsiderz/proxmox-scripts/main/ct/bambuddy.sh -o /tmp/bambuddy-install-host.sh
less /tmp/bambuddy-install-host.sh
bash /tmp/bambuddy-install-host.sh
```

Open `http://CONTAINER_IP:8000`. Configure authentication before allowing access by other users. Take a container backup before in-app updates; upstream updater is not transactional. If the UI requests an application restart, run `systemctl restart bambuddy` in the container. The Community Scripts `update` path is intentionally disabled for this app to avoid replacing the Git checkout.

For local testing from the repository root:

```bash
COMMUNITY_SCRIPTS_ROOT="$PWD" bash ct/bambuddy.sh
```

### Validation status

Bash syntax checked. Actual installation, service hardening, and a real upgrade between releases via Web UI still require a test LXC. Do not treat this as production-ready. The upstream engine is loaded from its moving main branch; review it before executing as root.

## Attribution

Bambuddy scripts are adapted from [community-scripts/ProxmoxVE](https://github.com/community-scripts/ProxmoxVE) (MIT; original author Adrian-RDA). Bambuddy is developed at [maziggy/bambuddy](https://github.com/maziggy/bambuddy).
