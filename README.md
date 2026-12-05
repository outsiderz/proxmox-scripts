# Proxmox Scripts

[Документация на русском языке](README.ru.md) | English

A small collection of independent LXC application installers. No fork of the full Community Scripts repository is required. The shared LXC creation engine is provided by [community-scripts/core](https://github.com/community-scripts/core). The launcher retrieves this project's own application installer.

## Bambuddy

Native Debian 13 LXC, 2 vCPU, 4 GB RAM, 20 GB disk (adjust in Advanced Settings). Latest non-prerelease GitHub release is selected at installation time. Bambuddy runs as a dedicated service account with a writable Git checkout and Python venv including pip, to support the upstream Web UI updater. App data lives under `/opt/bambuddy/data`. No Docker, no migration of an existing installation.

On the Proxmox host, review the script before running:

```bash
curl -fsSL https://raw.githubusercontent.com/outsiderz/proxmox-scripts/main/ct/bambuddy.sh -o /tmp/bambuddy-install-host.sh
less /tmp/bambuddy-install-host.sh
bash /tmp/bambuddy-install-host.sh
```

Open `http://CONTAINER_IP:8000`. Configure authentication before allowing access by other users. Take a container backup before in-app updates; upstream updater is not transactional. A systemd timer checks the current service invocation for successful native web updates, validates Python dependencies as the dedicated account, and restarts Bambuddy automatically. If the watcher does not recognize the upstream log format or validation fails, inspect `journalctl -u bambuddy-web-restart.service` and restart manually only after verifying the update. The Community Scripts `update` path is intentionally disabled for this app to avoid replacing the Git checkout.

For local testing from the repository root:

```bash
COMMUNITY_SCRIPTS_ROOT="$PWD" bash ct/bambuddy.sh
```

### Validation status

Validated on Proxmox VE 9.2.41, Debian 13, unprivileged LXC (2 vCPU, 4 GiB RAM, 20 GB disk), 2026-12-06. Clean install of v1.3.2 and native web update to v1.3.3b1-daily.20261205 were exercised; automatic restart was observed twice. Final installer revision fb6a17f installed 603 npm packages in 13 seconds; updater reported completion in 40 seconds, followed by automatic restart and WebSocket reconnection in 71 seconds total. SQLite WAL checkpoint and pip check succeeded. Timings depend on network conditions; registry.npmjs.org and cdn.sheetjs.com must be reachable. The upstream deprecated whatwg-encoding warning is harmless to this tested install.

Limitations: authenticated update, populated print archives, failed-update recovery and future upstream log changes have not been validated. The updater is not transactional; back up before updating. The watcher does not grant sudo to Bambuddy. Disable the automatic restart with `systemctl disable --now bambuddy-web-restart.timer` if required. The upstream engine is loaded from its moving main branch; review it before executing as root.

## Attribution

Bambuddy scripts are adapted from [community-scripts/ProxmoxVE](https://github.com/community-scripts/ProxmoxVE) (MIT; original author Adrian-RDA). Bambuddy is developed at [maziggy/bambuddy](https://github.com/maziggy/bambuddy).
