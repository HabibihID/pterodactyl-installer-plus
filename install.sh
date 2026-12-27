#!/bin/bash

set -e -o pipefail

######################################################################################
#                                                                                    #
# Project 'pterodactyl-installer-plus'                                               #
#                                                                                    #
# Copyright (C) 2018 - 2026, Vilhelm Prytz, <vilhelm@prytznet.se>                    #
# Copyright (C) 2026, pterodactyl-installer-plus contributors                       #
#                                                                                    #
#   This program is free software: you can redistribute it and/or modify             #
#   it under the terms of the GNU General Public License as published by             #
#   the Free Software Foundation, either version 3 of the License, or                #
#   (at your option) any later version.                                              #
#                                                                                    #
#   This program is distributed in the hope that it will be useful,                  #
#   but WITHOUT ANY WARRANTY; without even the implied warranty of                   #
#   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the                    #
#   GNU General Public License for more details.                                     #
#                                                                                    #
#   You should have received a copy of the GNU General Public License                #
#   along with this program.  If not, see <https://www.gnu.org/licenses/>.           #
#                                                                                    #
# https://github.com/pterodactyl-installer/pterodactyl-installer/blob/master/LICENSE #
# https://github.com/HabibihID/pterodactyl-installer-plus/blob/main/LICENSE #
#                                                                                    #
# This script is not associated with the official Pterodactyl Project.               #
#                                                                                    #
######################################################################################

export GITHUB_REPO="${GITHUB_REPO:-HabibihID/pterodactyl-installer-plus}"
export GITHUB_SOURCE="${GITHUB_SOURCE:-main}"
export SCRIPT_RELEASE="${SCRIPT_RELEASE:-v1.0.0}"
export GITHUB_BASE_URL="${GITHUB_BASE_URL:-https://raw.githubusercontent.com/$GITHUB_REPO}"

LOG_PATH="/var/log/pterodactyl-installer.log"

# check for curl
if ! [ -x "$(command -v curl)" ]; then
  echo "* curl is required in order for this script to work."
  echo "* install using apt (Debian and derivatives) or yum/dnf (CentOS)"
  exit 1
fi

# Detect a local git checkout. This makes `sudo bash install.sh` work before the
# repository has been pushed to GitHub (and for local development).
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  _self_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [ -f "$_self_dir/lib/lib.sh" ] && [ -f "$_self_dir/ui/themes.sh" ] && [ -f "$_self_dir/installers/themes.sh" ]; then
    export PTERO_LOCAL_MODE=true
    export PTERO_REPO_DIR="$_self_dir"
    _url_path="${_self_dir// /%20}"
    export GITHUB_URL="file://$_url_path"
  fi
fi

# Always remove lib.sh before downloading it (or copy the local one)
if [ "${PTERO_LOCAL_MODE:-false}" == "true" ]; then
  cp "$PTERO_REPO_DIR/lib/lib.sh" /tmp/lib.sh
else
  [ -f /tmp/lib.sh ] && rm -rf /tmp/lib.sh
  if ! curl -fsSL -o /tmp/lib.sh "$GITHUB_BASE_URL/$GITHUB_SOURCE/lib/lib.sh"; then
    echo "* ERROR: Could not download lib/lib.sh from $GITHUB_BASE_URL/$GITHUB_SOURCE." >&2
    echo "* If this repository has not been published yet, run scripts/set-github-repo.sh <owner/repo>," >&2
    echo "* or run install.sh from a local git clone instead of a curl one-liner." >&2
    exit 1
  fi
fi
# shellcheck source=lib/lib.sh
source /tmp/lib.sh

# ------------------ CLI arguments ----------------- #

usage() {
  cat <<EOF
Pterodactyl installer+ - panel, Wings, Nookure, Blueprint and themes in one script

Usage:
  bash install.sh [--help]
  bash install.sh [--theme [<id>] [theme options]]
  bash install.sh --update-themes
  bash install.sh --nookure [Nookure options]
  bash install.sh --list-themes

Theme options:
  --theme [<id>]              Open the interactive theme menu, or install <id>
                              without questions. IDs: see --list-themes, or
                              custom, blueprint. "nookure" equals --nookure
  --update-themes             Update every installed free theme to its latest release
  --theme-file <path|url>     .blueprint file for --theme nebula / --theme custom
                              (also works as a custom package for free theme IDs)
  --theme-version <version>   Install another release of a free theme, or "latest"
  --sha256 <hex>              Expected SHA-256 for --theme-file / --theme-version
  --no-backup                 Skip the automatic panel backup before theme changes
  --list-themes               Print the theme catalogue and exit
  -h, --help                  Print this help and exit

Nookure options:
  --nookure                   Update an existing Panel with the Nookure fork
  --nookure-version <tag>    Use "latest" or a Nookure release tag
  --nookure-sha256 <hex>     Override the expected SHA-256 for panel.tar.gz
  --allow-downgrade           Install Nookure even if it is based on an older Panel

Theme environment variables:
  PANEL_DIR                   Panel directory (default: /var/www/pterodactyl)
  BACKUP_DIR                  Backup directory (default: /var/backups/pterodactyl-installer)

Examples:
  bash install.sh --theme nebula --theme-file /root/nebula.blueprint
  bash install.sh --theme lumen
  bash install.sh --theme custom --theme-file https://example.com/theme.blueprint
  bash install.sh --nookure --nookure-version latest
  bash install.sh --list-themes

Nebula is a paid theme. Buy it from the official vendor and pass the purchased
.blueprint file to this script; it is never downloaded or bundled for free.
EOF
}

THEME_CLI=false
THEME_NONINTERACTIVE=false
NOOKURE_CLI=false
NOOKURE_NONINTERACTIVE=false
LIST_THEMES=false
export THEME_NONINTERACTIVE
export NOOKURE_NONINTERACTIVE

while [ $# -gt 0 ]; do
  case "$1" in
  -h | --help)
    usage
    exit 0
    ;;
  --list-themes)
    LIST_THEMES=true
    shift
    ;;
  --theme)
    shift
    # Nookure replaces the whole Panel, so it has its own installer.
    if [ "${1:-}" == nookure ]; then
      NOOKURE_CLI=true
      NOOKURE_NONINTERACTIVE=true
      export NOOKURE_NONINTERACTIVE
      shift
      continue
    fi
    THEME_CLI=true
    if [ $# -gt 0 ] && [[ "$1" != -* ]]; then
      export THEME_ID="$1"
      THEME_NONINTERACTIVE=true
      export THEME_NONINTERACTIVE
      shift
    fi
    ;;
  --update-themes)
    THEME_CLI=true
    THEME_NONINTERACTIVE=true
    export THEME_NONINTERACTIVE THEME_ACTION=update
    shift
    ;;
  --allow-downgrade)
    export NOOKURE_ALLOW_DOWNGRADE=true
    shift
    ;;
  --nookure)
    NOOKURE_CLI=true
    NOOKURE_NONINTERACTIVE=true
    export NOOKURE_NONINTERACTIVE
    shift
    ;;
  --nookure-version)
    [ $# -ge 2 ] || {
      error "--nookure-version requires a release tag or latest."
      exit 2
    }
    export NOOKURE_VERSION="$2"
    shift 2
    ;;
  --nookure-sha256)
    [ $# -ge 2 ] || {
      error "--nookure-sha256 requires a hex digest."
      exit 2
    }
    export NOOKURE_SHA256="$2"
    shift 2
    ;;
  --theme-file)
    [ $# -ge 2 ] || {
      error "--theme-file requires a path or URL."
      exit 2
    }
    export THEME_FILE="$2"
    shift 2
    ;;
  --theme-version)
    [ $# -ge 2 ] || {
      error "--theme-version requires a version."
      exit 2
    }
    export THEME_VERSION="$2"
    shift 2
    ;;
  --sha256)
    [ $# -ge 2 ] || {
      error "--sha256 requires a hex digest."
      exit 2
    }
    export THEME_SHA256="$2"
    shift 2
    ;;
  --no-backup)
    export SKIP_BACKUP=true
    shift
    ;;
  *)
    error "Unknown option: $1"
    usage
    exit 2
    ;;
  esac
done

if [ "$LIST_THEMES" == true ]; then
  load_themes_lib || {
    error "Could not load lib/themes.sh"
    exit 1
  }
  print_brake 70
  output "Pterodactyl installer+ theme catalogue"
  print_brake 70
  theme_print_catalog
  print_brake 70
  output "Install one with: bash install.sh --theme <id> [--theme-file <path|url>]"
  output "Nebula is paid: purchase it from the official vendor to receive nebula.blueprint."
  exit 0
fi

if [ "$THEME_CLI" != true ] && [ "$NOOKURE_CLI" != true ] &&
  { [ -n "${THEME_FILE:-}" ] || [ -n "${THEME_VERSION:-}" ] || [ -n "${THEME_SHA256:-}" ] || [ "${SKIP_BACKUP:-false}" == true ]; }; then
  error "--theme-file, --theme-version, --sha256 and --no-backup must be used together with --theme."
  exit 2
fi

if [ "$THEME_CLI" == true ] && [ "$NOOKURE_CLI" == true ]; then
  error "--theme and --nookure cannot be used together."
  exit 2
fi
if [ "$NOOKURE_CLI" != true ] && { [ -n "${NOOKURE_VERSION:-}" ] || [ -n "${NOOKURE_SHA256:-}" ]; }; then
  error "--nookure-version and --nookure-sha256 must be used together with --nookure."
  exit 2
fi
if [ "$NOOKURE_CLI" == true ] && [ "${SKIP_BACKUP:-false}" == true ]; then
  error "Nookure updates always require the mandatory Panel backup."
  exit 2
fi
if [ "$NOOKURE_CLI" == true ] &&
  { [ -n "${THEME_FILE:-}" ] || [ -n "${THEME_VERSION:-}" ] || [ -n "${THEME_SHA256:-}" ]; }; then
  error "Blueprint theme options cannot be used together with --nookure."
  exit 2
fi

# ------------------ Installer execution ------------------ #

execute() {
  if [[ -n $2 ]]; then
    INSTALL_SETTINGS=$(mktemp)
    export INSTALL_SETTINGS
    trap 'rm -f "$INSTALL_SETTINGS"' EXIT
  fi
  echo -e "\n\n* pterodactyl-installer-plus $(date) \n\n" >>"$LOG_PATH"

  local action ui_action
  action="$1"
  ui_action="${action//_canary/}"
  [[ "$action" == *"canary"* ]] && export GITHUB_SOURCE="main" && export SCRIPT_RELEASE="canary"
  update_lib_source
  run_ui "$ui_action" |& tee -a "$LOG_PATH" || return 1

  # Blueprint themes only exist for Panel v1.
  if [[ "$ui_action" == "panel" && "${SKIP_THEME_PROMPT:-false}" != "true" ]] &&
    grep -Eqs "'version' => '1\." "${PANEL_DIR:-/var/www/pterodactyl}/config/app.php"; then
    echo -n "* Do you want to install a theme now (Blueprint, Nebula, Darkenate, Lumen, ...)? (y/N): "
    read -r CONFIRM_THEME || CONFIRM_THEME=""
    if is_yes "$CONFIRM_THEME"; then
      execute "themes" || warning "The theme step failed. Run install.sh --theme later to try again."
    fi
  fi

  if [[ -n $2 ]]; then
    echo -e -n "* Installation of $1 completed. Do you want to proceed to $2 installation? (y/N): "
    read -r CONFIRM || CONFIRM=""
    if is_yes "$CONFIRM"; then
      execute "$2"
    else
      error "Installation of $2 aborted."
      exit 1
    fi
  fi
}

# Non-interactive theme install: bash install.sh --theme <id> [...]
if [ "$THEME_CLI" == true ]; then
  execute "themes"
  rm -rf /tmp/lib.sh
  exit 0
fi

if [ "$NOOKURE_CLI" == true ]; then
  execute "nookure"
  rm -rf /tmp/lib.sh
  exit 0
fi

welcome ""

done=false
while [ "$done" == false ]; do
  options=(
    "Install the panel"
    "Install Wings"
    "Install both [0] and [1] on the same machine (wings script runs after panel)"
    "Install / manage themes (Blueprint, Nebula, Darkenate, Lumen and more)"
    "Install/update Nookure Panel fork (full Panel replacement)"
    $'Uninstall panel or wings\n'

    "Install panel with canary version of the script (lives in the branch, may be broken!)"
    "Install Wings with canary version of the script (may be broken!)"
    "Install both [6] and [7] on the same machine (wings script runs after panel)"
    "Uninstall panel or wings with canary version of the script (may be broken!)"
  )

  actions=(
    "panel"
    "wings"
    "panel;wings"
    "themes"
    "nookure"
    "uninstall"

    "panel_canary"
    "wings_canary"
    "panel_canary;wings_canary"
    "uninstall_canary"
  )

  output "What would you like to do?"

  for i in "${!options[@]}"; do
    output "[$i] ${options[$i]}"
  done

  echo -n "* Input 0-$((${#actions[@]} - 1)): "
  read -r action || {
    error "No input available. Run this script in an interactive terminal."
    exit 1
  }

  [ -z "$action" ] && error "Input is required" && continue

  if [[ ! "$action" =~ ^[0-9]$ ]] || ((action >= ${#actions[@]})); then
    error "Invalid option"
    continue
  fi
  done=true
  IFS=";" read -r i1 i2 <<<"${actions[$action]}"
  execute "$i1" "$i2"
done

# Remove lib.sh, so next time the script is run, the newest version is downloaded.
rm -rf /tmp/lib.sh
