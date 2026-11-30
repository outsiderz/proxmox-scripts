#!/usr/bin/env bash
# Based on community-scripts/ProxmoxVE (MIT), Author: Adrian-RDA.
# Copyright (c) 2021-2026 tteck | community-scripts ORG
# Source: https://github.com/maziggy/bambuddy

# This repository contains only application scripts; the shared engine is upstream.
export COMMUNITY_SCRIPTS_URL="${COMMUNITY_SCRIPTS_URL:-https://raw.githubusercontent.com/outsiderz/proxmox-scripts/main}"
export COMMUNITY_SCRIPTS_CORE_URL="${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}"
_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "$COMMUNITY_SCRIPTS_CORE_URL/core/build.func")

APP="Bambuddy"
var_tags="${var_tags:-media;3d-printing}"
var_cpu="${var_cpu:-2}"
var_ram="${var_ram:-4096}"
var_disk="${var_disk:-20}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  if [[ -d /opt/bambuddy/.git ]]; then
    msg_ok "Use Bambuddy's built-in Web UI updater."
    exit 0
  fi
  msg_error "Not a Git-based installation. No files have been changed."
  exit 1
}

start
build_container
description
msg_ok "Completed Successfully!\n"
echo -e "${GATEWAY}${BGN}http://${IP}:8000${CL}"
