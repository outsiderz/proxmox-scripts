#!/usr/bin/env bash
# Based on community-scripts/ProxmoxVE (MIT), Author: Adrian-RDA.
# Copyright (c) 2021-2026 tteck | community-scripts ORG
# Source: https://github.com/maziggy/bambuddy

# Install a narrowly scoped restart watcher outside the writable application tree.
# Also usable on existing native installations without reinstalling Bambuddy.
enable_web_restart() (
  set -eu
  [[ "$(id -u)" == 0 ]]
  [[ "$(systemctl show -p User --value bambuddy.service)" == bambuddy ]]
  [[ -d /opt/bambuddy/.git ]]
  install -d -m 0755 /usr/local/libexec
  cat > /usr/local/libexec/bambuddy-web-restart <<'WATCHER'
#!/usr/bin/env bash
set -euo pipefail
systemctl is-active --quiet bambuddy.service || exit 0
invocation=$(systemctl show -p InvocationID --value bambuddy.service)
[[ "$invocation" =~ ^[a-f0-9]{32}$ ]] || exit 0
# Read only the current service invocation. A restart creates a new invocation,
# so a previous success cannot cause a restart loop. No application credentials
# or root execution of application-owned scripts are needed.
state=$(journalctl --quiet --no-pager -o cat "_SYSTEMD_INVOCATION_ID=$invocation" |
  awk '
    /backend[.]app[.]api[.]routes[.]updates/ {
      if (/Using git at:/) { state="running"; failed=0 }
      if (/pip install warning:|Frontend build warning:|Update failed|Git fetch failed|Git reset failed|timed out|keeping the pre-built frontend/) { failed=1; state="failed" }
      if (/Update completed successfully/ && state=="running" && !failed) state="complete"
    }
    END { print state }
  ')
[[ "$state" == complete ]] || exit 0
# Validate dependencies under the application UID, never as root.
if ! timeout 30 runuser -u bambuddy -- /opt/bambuddy/venv/bin/python -m pip --no-cache-dir check; then
  echo "Bambuddy update restart skipped: pip check failed" >&2
  exit 0
fi
# Avoid acting on an obsolete invocation if another administrator restarted it.
[[ "$(systemctl show -p InvocationID --value bambuddy.service)" == "$invocation" ]] || exit 0
echo "Bambuddy web update completed; restarting service"
systemctl try-restart bambuddy.service
WATCHER
  chown root:root /usr/local/libexec/bambuddy-web-restart
  chmod 0755 /usr/local/libexec/bambuddy-web-restart
  cat > /etc/systemd/system/bambuddy-web-restart.service <<'UNIT'
[Unit]
Description=Restart Bambuddy after a successful native web update

[Service]
Type=oneshot
ExecStart=/usr/local/libexec/bambuddy-web-restart
TimeoutStartSec=90
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
UNIT
  cat > /etc/systemd/system/bambuddy-web-restart.timer <<'UNIT'
[Unit]
Description=Check for completed Bambuddy web updates

[Timer]
OnBootSec=45s
OnUnitInactiveSec=30s
AccuracySec=5s
Unit=bambuddy-web-restart.service

[Install]
WantedBy=timers.target
UNIT
  systemctl daemon-reload
  systemctl enable --now bambuddy-web-restart.timer
)

if [[ "${1:-}" == --enable-web-restart ]]; then
  enable_web_restart
  exit $?
fi

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

msg_info "Installing Dependencies"
$STD apt install -y git jq curl ca-certificates ffmpeg libglib2.0-0 python3 python3-venv
NODE_VERSION="22" setup_nodejs
msg_ok "Installed Dependencies"

APP_DIR=/opt/bambuddy
APP_USER=bambuddy
if [[ -e "$APP_DIR" ]]; then
  msg_error "Installation directory already exists; refusing to overwrite it."
  exit 1
fi

msg_info "Resolving Latest Stable Release"
# The public REST API can return 403 when a shared IP exhausts its quota.
# GitHub's canonical latest-release URL redirects to the stable release tag.
RELEASE_PREFIX="https://github.com/maziggy/bambuddy/releases/tag/"
RELEASE_URL=$(curl -fsSL --retry 2 --connect-timeout 15 --max-time 60 \
  -o /dev/null -w '%{url_effective}' \
  https://github.com/maziggy/bambuddy/releases/latest) || RELEASE_URL=""
RELEASE_TAG=""
if [[ "$RELEASE_URL" == "$RELEASE_PREFIX"* ]]; then
  RELEASE_TAG="${RELEASE_URL#"$RELEASE_PREFIX"}"
fi
# Fall back to the REST endpoint only if the web redirect could not be resolved.
if [[ ! "$RELEASE_TAG" =~ ^v?[0-9]+(\.[0-9]+){2,}$ ]]; then
  if RELEASE_JSON=$(curl -fsSL --retry 2 --connect-timeout 15 --max-time 60 \
      https://api.github.com/repos/maziggy/bambuddy/releases/latest); then
    RELEASE_TAG=$(jq -er 'select(.draft == false and .prerelease == false) | .tag_name | strings | select(length > 0)' <<<"$RELEASE_JSON") || RELEASE_TAG=""
  else
    RELEASE_TAG=""
  fi
fi
if [[ ! "$RELEASE_TAG" =~ ^v?[0-9]+(\.[0-9]+){2,}$ ]]; then
  msg_error "Could not resolve the latest stable Bambuddy release. Check access to github.com and api.github.com."
  exit 1
fi
git check-ref-format "refs/tags/$RELEASE_TAG"
msg_ok "Selected $RELEASE_TAG"

msg_info "Creating Service Account and Git Checkout"
$STD useradd --system --user-group --create-home --home-dir /var/lib/bambuddy --shell /usr/sbin/nologin "$APP_USER"
install -d -o "$APP_USER" -g "$APP_USER" "$APP_DIR"
# Fetch only the selected release snapshot. The upstream updater fetches tags
# explicitly; avoid downloading the complete repository history on install.
# A partial clone also avoids historical blobs during subsequent tag fetches.
if ! runuser -u "$APP_USER" -- git -c http.lowSpeedLimit=1024 -c http.lowSpeedTime=120 clone \
  --depth 1 --single-branch --filter=blob:none --progress --branch "$RELEASE_TAG" \
  https://github.com/maziggy/bambuddy.git "$APP_DIR"; then
  msg_error "Git clone failed. Check GitHub connectivity."
  exit 1
fi
# Preserve a usable branch fetch refspec even when cloning a detached tag.
$STD runuser -u "$APP_USER" -- git -C "$APP_DIR" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
$STD runuser -u "$APP_USER" -- git -C "$APP_DIR" config http.lowSpeedLimit 1024
$STD runuser -u "$APP_USER" -- git -C "$APP_DIR" config http.lowSpeedTime 120
HEAD_SHA=$(runuser -u "$APP_USER" -- git -C "$APP_DIR" rev-parse HEAD)
TAG_SHA=$(runuser -u "$APP_USER" -- git -C "$APP_DIR" rev-parse "refs/tags/$RELEASE_TAG^{commit}")
if [[ "$HEAD_SHA" != "$TAG_SHA" ]]; then
  msg_error "Checkout does not match release tag."
  exit 1
fi
msg_ok "Checked out $RELEASE_TAG ($HEAD_SHA)"

msg_info "Setting up Python Environment"
cd "$APP_DIR"
$STD runuser -u "$APP_USER" -- python3 -m venv venv
$STD runuser -u "$APP_USER" -- "$APP_DIR/venv/bin/python" -m pip install --upgrade pip
REQUIREMENTS=requirements.lock
[[ -f "$REQUIREMENTS" ]] || REQUIREMENTS=requirements.txt
$STD runuser -u "$APP_USER" -- "$APP_DIR/venv/bin/python" -m pip install -r "$REQUIREMENTS"
msg_ok "Set up Python Environment"

msg_info "Building Frontend"
cd "$APP_DIR/frontend"
# Keep npm's normal TLS verification; tolerate transient registry failures.
$STD runuser -u "$APP_USER" -- npm config set fetch-retries 5
$STD runuser -u "$APP_USER" -- npm config set fetch-retry-mintimeout 5000
$STD runuser -u "$APP_USER" -- npm config set fetch-retry-maxtimeout 30000
$STD runuser -u "$APP_USER" -- npm config set fetch-timeout 120000
$STD runuser -u "$APP_USER" -- npm config set maxsockets 10
$STD runuser -u "$APP_USER" -- npm config set prefer-offline true
for attempt in 1 2 3; do
  if runuser -u "$APP_USER" -- npm ci --no-audit --no-fund; then
    break
  fi
  if (( attempt == 3 )); then
    msg_error "npm ci failed after three attempts. Check npm logs."
    exit 1
  fi
  printf '\n npm ci attempt %s/3 failed; retrying in 10 seconds (cached downloads retained).\n' "$attempt" >&2
  sleep 10
done
$STD runuser -u "$APP_USER" -- npm run build
cd "$APP_DIR"
msg_ok "Built Frontend"

msg_info "Configuring Bambuddy"
install -d -o "$APP_USER" -g "$APP_USER" "$APP_DIR/data" "$APP_DIR/logs"
cat > "$APP_DIR/.env" <<'ENV'
DEBUG=false
LOG_LEVEL=INFO
LOG_TO_FILE=true
ENV
chown "$APP_USER:$APP_USER" "$APP_DIR/.env"
chmod 600 "$APP_DIR/.env"
msg_ok "Configured Bambuddy"

msg_info "Creating Service"
cat > /etc/systemd/system/bambuddy.service <<'UNIT'
[Unit]
Description=Bambuddy - Bambu Lab Print Management
Documentation=https://github.com/maziggy/bambuddy
After=network.target

[Service]
Type=simple
User=bambuddy
Group=bambuddy
WorkingDirectory=/opt/bambuddy
EnvironmentFile=/opt/bambuddy/.env
Environment=DATA_DIR=/opt/bambuddy/data
Environment=LOG_DIR=/opt/bambuddy/logs
Environment=HOME=/var/lib/bambuddy
Environment=PATH=/opt/bambuddy/venv/bin:/usr/local/bin:/usr/bin:/bin
Environment=NPM_CONFIG_CACHE=/var/lib/bambuddy/.npm
ExecStart=/opt/bambuddy/venv/bin/uvicorn backend.app.main:app --host 0.0.0.0 --port 8000 --loop asyncio --timeout-graceful-shutdown 5
Restart=on-failure
RestartSec=5
TimeoutStopSec=30
AmbientCapabilities=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/opt/bambuddy /var/lib/bambuddy

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable -q --now bambuddy
for ((attempt=0; attempt<90; attempt++)); do
  if systemctl is-active --quiet bambuddy && curl -fs --max-time 3 http://127.0.0.1:8000/api/v1/updates/version | jq -e 'type == "object" and (.version | type == "string")' >/dev/null; then
    break
  fi
  sleep 2
done
if (( attempt == 90 )); then
  journalctl -u bambuddy -n 50 --no-pager >&2
  msg_error "Bambuddy did not become ready on port 8000."
  exit 1
fi
msg_ok "Created Service"

msg_info "Enabling Web Update Restart Timer"
enable_web_restart
msg_ok "Enabled Web Update Restart Timer"

motd_ssh
customize
cleanup_lxc
