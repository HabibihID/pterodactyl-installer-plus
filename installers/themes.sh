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
# https://github.com/pterodactyl-installer/pterodactyl-installer/blob/master/LICENSE #
#                                                                                    #
# This script is not associated with the official Pterodactyl Project.               #
#                                                                                    #
######################################################################################

fn_exists() { declare -F "$1" >/dev/null; }
if ! fn_exists lib_loaded; then
  # shellcheck source=lib/lib.sh
  source /tmp/lib.sh || source <(curl -sSL "$GITHUB_BASE_URL/$GITHUB_SOURCE"/lib/lib.sh)
  ! fn_exists lib_loaded && echo "* ERROR: Could not load lib script" && exit 1
fi

load_themes_lib || {
  error "Could not load the theme library."
  exit 1
}
load_panel_backup_lib || {
  error "Could not load the shared panel backup library."
  exit 1
}

export PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
export BACKUP_DIR="${BACKUP_DIR:-/var/backups/pterodactyl-installer}"
export THEME_ACTION="${THEME_ACTION:-install}"
export THEME_ID="${THEME_ID:-}"
export THEME_FILE="${THEME_FILE:-}"
export THEME_VERSION="${THEME_VERSION:-}"
export THEME_SHA256="${THEME_SHA256:-}"
export SKIP_BACKUP="${SKIP_BACKUP:-false}"
export SKIP_DB_BACKUP="${SKIP_DB_BACKUP:-false}"
export PANEL_BACKUP_PREFIX="${PANEL_BACKUP_PREFIX:-panel}"
export PANEL_BACKUP_DESCRIPTION="${PANEL_BACKUP_DESCRIPTION:-Panel}"

THEME_PACKAGE_FILE=""
THEME_INSTALL_ID=""

cleanup_theme_package() {
  [ -z "$THEME_PACKAGE_FILE" ] || rm -f -- "$THEME_PACKAGE_FILE"
}
trap cleanup_theme_package EXIT

valid_extension_id() {
  [[ "$1" =~ ^[a-z]+$ ]]
}

verify_sha256() {
  local expected="$1" file="$2" actual

  [ -z "$expected" ] && return 0
  [[ "$expected" =~ ^[[:xdigit:]]{64}$ ]] || {
    error "SHA-256 must contain exactly 64 hexadecimal characters."
    return 1
  }
  actual=$(sha256sum -- "$file" | awk '{print $1}')
  if [ "${actual,,}" != "${expected,,}" ]; then
    error "SHA-256 verification failed for $(basename "$file")."
    output "Expected: $expected"
    output "Actual:   $actual"
    return 1
  fi
  output "SHA-256 verified for $(basename "$file")."
}

private_or_reserved_ip() {
  local address="$1" second lower

  case "$address" in
  0.* | 10.* | 127.* | 169.254.* | 192.0.0.* | 192.0.2.* | \
    192.168.* | 198.18.* | 198.19.* | 198.51.100.* | 203.0.113.* | \
    224.* | 240.* | 255.*)
    return 0
    ;;
  esac
  if [[ "$address" =~ ^100\.([0-9]+)\. ]]; then
    second="${BASH_REMATCH[1]}"
    ((10#$second >= 64 && 10#$second <= 127)) && return 0
  fi
  if [[ "$address" =~ ^172\.([0-9]+)\. ]]; then
    second="${BASH_REMATCH[1]}"
    ((10#$second >= 16 && 10#$second <= 31)) && return 0
  fi
  lower="${address,,}"
  case "$lower" in
  :: | ::1 | 0:* | 2001:db8:* | fc* | fd* | fe80:* | ff* | ::ffff:*)
    return 0
    ;;
  esac
  return 1
}

validate_remote_theme_url() {
  local source="$1" authority addresses address

  [[ "$source" =~ ^https://[^/]+/ ]] || {
    error "Theme URLs must use HTTPS and include a path."
    return 1
  }
  authority="${source#https://}"
  authority="${authority%%/*}"
  [[ "$authority" =~ ^[A-Za-z0-9.-]+$ ]] || {
    error "Theme URLs must not contain credentials, ports, or an IPv6 literal."
    return 1
  }
  addresses=$(getent ahosts "$authority" 2>/dev/null | awk '{print $1}' | sort -u)
  [ -n "$addresses" ] || {
    error "Could not resolve the theme URL host: $authority"
    return 1
  }
  while IFS= read -r address; do
    if private_or_reserved_ip "$address"; then
      error "Theme URL resolves to a private or reserved address: $authority"
      return 1
    fi
  done <<<"$addresses"
}

# Follow redirects one hop at a time so that every host is checked. GitHub
# release downloads always redirect once.
download_user_url() {
  local url="$1" destination="$2" response hop

  for hop in 1 2 3 4 5; do
    validate_remote_theme_url "$url" || return 1
    response=$(curl -fsS --proto '=https' --max-redirs 0 -o "$destination" \
      -w '%{http_code} %{redirect_url}' "$url") || {
      error "Could not download $url"
      return 1
    }
    [[ "$response" == 3* ]] || return 0
    url="${response#* }"
  done
  error "Too many redirects (stopped after $hop): $1"
  return 1
}

download_or_copy() {
  local source="$1" destination="$2" user_source="${3:-false}"

  if [ -f "$source" ]; then
    cp -- "$source" "$destination"
  elif [[ "$source" =~ ^https:// ]]; then
    if [ "$user_source" == true ]; then
      download_user_url "$source" "$destination"
    else
      curl -fsSL -o "$destination" "$source"
    fi
  else
    error "Theme source must be a readable local file or an HTTPS URL: $source"
    return 1
  fi
}

validate_blueprint_archive() {
  local package="$1" listing entry component
  local components=()

  unzip -tqq "$package" >/dev/null || {
    error "The theme file is not a valid ZIP/.blueprint archive."
    return 1
  }

  listing=$(unzip -Z1 "$package")
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    case "$entry" in
    /* | *\\*)
      error "Unsafe path in theme archive: $entry"
      return 1
      ;;
    esac
    IFS='/' read -r -a components <<<"$entry"
    for component in "${components[@]}"; do
      if [ "$component" == ".." ]; then
        error "Unsafe path in theme archive: $entry"
        return 1
      fi
    done
  done <<<"$listing"

  # Not `unzip | grep -q`: grep exits at the first match, unzip then dies from
  # SIGPIPE and pipefail turns a valid archive into an error.
  grep -Fxq 'conf.yml' <<<"$listing" || {
    error "The theme archive must contain conf.yml."
    return 1
  }
}

blueprint_identifier() {
  local package="$1"
  unzip -p "$package" conf.yml |
    sed -nE "s/^[[:space:]]*identifier:[[:space:]]*[\"']?([^\"']+)[\"']?[[:space:]]*$/\1/p" |
    head -n 1
}

resolve_github_theme() {
  local id="$1" repo asset requested endpoint response url digest

  repo=$(theme_get "$id" repo)
  asset=$(theme_get "$id" asset)
  requested="${THEME_VERSION:-}"

  if [ -z "$requested" ]; then
    THEME_SOURCE_URL=$(theme_get "$id" url)
    THEME_EXPECTED_SHA256=$(theme_get "$id" sha256)
    output "Using pinned $(theme_get "$id" name) release $(theme_get "$id" version)."
    return 0
  fi

  [[ "$requested" == "latest" || "$requested" =~ ^[A-Za-z0-9._-]+$ ]] || {
    error "Invalid theme version: $requested"
    return 1
  }
  ensure_jq
  if [ "$requested" == "latest" ]; then
    endpoint="https://api.github.com/repos/$repo/releases/latest"
  else
    endpoint="https://api.github.com/repos/$repo/releases/tags/$requested"
  fi
  response=$(curl -fsSL "$endpoint") || {
    error "Could not retrieve the $id release metadata."
    return 1
  }
  url=$(jq -er --arg asset "$asset" \
    '.assets[]? | select(.name == $asset) | .browser_download_url' <<<"$response" | head -n 1) || {
    error "Release $requested does not contain $asset."
    return 1
  }
  digest=$(jq -r --arg asset "$asset" \
    '.assets[]? | select(.name == $asset) | (.digest // "")' <<<"$response" | head -n 1)
  digest="${digest#sha256:}"
  THEME_SOURCE_URL="$url"
  THEME_EXPECTED_SHA256="${THEME_SHA256:-$digest}"
  output "Resolved $id release ${requested}."
}

prepare_theme_package() {
  local id="$THEME_ID" source expected identifier user_source=false

  [ -n "$id" ] || {
    error "A theme ID is required."
    return 1
  }
  if [ "$id" != "custom" ] && [ "$id" != "blueprint" ] && ! theme_exists "$id"; then
    error "Unknown theme ID: $id"
    output "Run install.sh --list-themes to see available IDs."
    return 1
  fi
  if [ "$id" == "blueprint" ]; then
    error "Blueprint itself does not use a .blueprint theme package."
    return 1
  fi

  THEME_PACKAGE_FILE=$(mktemp --tmpdir pterodactyl-theme.XXXXXX.blueprint)
  if [ -n "$THEME_FILE" ]; then
    source="$THEME_FILE"
    expected="$THEME_SHA256"
    user_source=true
  elif [ "$id" == "custom" ]; then
    error "Custom themes require --theme-file or THEME_FILE."
    return 1
  elif [ "$(theme_get "$id" source)" == "user" ]; then
    error "Nebula is a paid theme and requires your purchased nebula.blueprint file."
    output "Purchase: https://www.sourcexchange.net/products/nebula"
    output "Alternative marketplace: https://builtbybit.com/resources/nebula.32442"
    return 1
  else
    [ -z "$THEME_SHA256" ] || expected="$THEME_SHA256"
    resolve_github_theme "$id"
    source="$THEME_SOURCE_URL"
    expected="${THEME_SHA256:-$THEME_EXPECTED_SHA256}"
  fi

  download_or_copy "$source" "$THEME_PACKAGE_FILE" "$user_source"
  verify_sha256 "$expected" "$THEME_PACKAGE_FILE"
  validate_blueprint_archive "$THEME_PACKAGE_FILE"

  identifier=$(blueprint_identifier "$THEME_PACKAGE_FILE")
  valid_extension_id "$identifier" || {
    error "conf.yml must contain a lowercase alphabetic identifier."
    return 1
  }
  [ "$identifier" != "blueprint" ] || {
    error "The reserved identifier 'blueprint' cannot be installed as a theme."
    return 1
  }
  if [ "$id" != "custom" ] && [ "$identifier" != "$id" ]; then
    error "The archive identifier '$identifier' does not match the selected theme '$id'."
    return 1
  fi
  THEME_INSTALL_ID="$identifier"
}

panel_owner() {
  local owner group fallback
  owner=$(stat -c '%U' "$PANEL_DIR" 2>/dev/null || true)
  group=$(stat -c '%G' "$PANEL_DIR" 2>/dev/null || true)
  if [ -z "$owner" ] || [ "$owner" == "root" ] || [ -z "$group" ] || [ "$group" == "root" ]; then
    case "$OS" in
    rocky | almalinux) fallback="nginx" ;;
    *) fallback="www-data" ;;
    esac
    owner="$fallback"
    group="$fallback"
  fi
  printf '%s:%s\n' "$owner" "$group"
}

ensure_blueprint_dependencies() {
  local packages=() command_name
  local command_package_pairs="curl:curl wget:wget unzip:unzip zip:zip git:git gpg:gnupg"
  local pair package

  for pair in $command_package_pairs; do
    command_name="${pair%%:*}"
    package="${pair#*:}"
    command -v "$command_name" >/dev/null 2>&1 || packages+=("$package")
  done
  if [ "${#packages[@]}" -gt 0 ]; then
    update_repos true
    install_packages "${packages[*]}" true
  fi

  if ! command -v node >/dev/null 2>&1 ||
    [ "$(node --version | sed -nE 's/^v([0-9]+).*/\1/p')" -lt 22 ]; then
    case "$OS" in
    ubuntu | debian)
      curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
      install_packages nodejs true
      ;;
    rocky | almalinux)
      curl -fsSL https://rpm.nodesource.com/setup_22.x | bash -
      install_packages nodejs true
      ;;
    *)
      error "Node.js 22 or newer is required to install Blueprint."
      return 1
      ;;
    esac
  fi
  command -v yarn >/dev/null 2>&1 || npm install -g yarn

  if ! command -v php >/dev/null 2>&1; then
    if [ -x "$PHP_BIN" ]; then
      ln -sf "$PHP_BIN" /usr/local/bin/php
    else
      error "The php command is required by Blueprint."
      return 1
    fi
  fi
}

ensure_blueprint_shortcut() {
  local helper temporary

  command -v blueprint >/dev/null 2>&1 && return 0
  helper="$PANEL_DIR/scripts/helpers/blueprint"
  [ -f "$helper" ] || return 1
  temporary=$(mktemp)
  sed "s~BLUEPRINT_FOLDER_HERE~$PANEL_DIR~g" "$helper" >"$temporary"
  install -m 755 "$temporary" /usr/local/bin/blueprint
  rm -f -- "$temporary"
}

install_blueprint() {
  local response release_url release_digest archive owner

  blueprint_is_installed && return 0
  output "Installing Blueprint framework..."
  ensure_blueprint_dependencies
  ensure_jq

  response=$(curl -fsSL https://api.github.com/repos/BlueprintFramework/framework/releases/latest) || {
    error "Could not retrieve the latest Blueprint release."
    return 1
  }
  release_url=$(jq -r '.assets[]? | select(.name == "release.zip") | .browser_download_url' <<<"$response" |
    head -n 1)
  [ -n "$release_url" ] || release_url="https://github.com/BlueprintFramework/framework/releases/latest/download/release.zip"
  release_digest=$(jq -r '.assets[]? | select(.name == "release.zip") | (.digest // "")' <<<"$response" |
    head -n 1)
  release_digest="${release_digest#sha256:}"
  archive=$(mktemp --tmpdir blueprint-release.XXXXXX.zip)
  curl -fsSL -o "$archive" "$release_url"
  verify_sha256 "$release_digest" "$archive"
  unzip -oq "$archive" -d "$PANEL_DIR"
  rm -f -- "$archive"

  [ -f "$PANEL_DIR/blueprint.sh" ] || {
    error "The Blueprint release did not contain blueprint.sh."
    return 1
  }
  owner=$(panel_owner)
  if [ ! -f "$PANEL_DIR/.blueprintrc" ]; then
    {
      printf 'OWNERSHIP="%s"\n' "$owner"
      printf 'WEBUSER="%s"\n' "${owner%%:*}"
      printf 'USERSHELL="/bin/bash"\n'
    } >"$PANEL_DIR/.blueprintrc"
    chmod 600 "$PANEL_DIR/.blueprintrc"
  fi
  chmod +x "$PANEL_DIR/blueprint.sh"
  (cd "$PANEL_DIR" && printf 'y\n' | bash blueprint.sh)
  ensure_blueprint_shortcut || true
  blueprint_is_installed || {
    error "Blueprint installation completed without its installed marker/command."
    return 1
  }
  success "Blueprint installed."
}

# Blueprint exits with status 0 even when the frontend build failed, which
# leaves the Panel answering every page with an error 500.
verify_panel_build() {
  [ -s "$PANEL_DIR/public/assets/manifest.json" ] && return 0
  error "The Panel frontend build failed, so the Panel is currently broken."
  output "Read the build errors above. Fix the cause and run: cd $PANEL_DIR && blueprint -build"
  [ "$SKIP_BACKUP" == true ] || output "To roll back, restore the newest panel-backup archive from $BACKUP_DIR."
  return 1
}

# Copy the prepared package into the Panel and install it with Blueprint.
install_prepared_package() {
  local destination="$PANEL_DIR/$THEME_INSTALL_ID.blueprint"

  cp -- "$THEME_PACKAGE_FILE" "$destination"
  chmod 644 "$destination"
  output "Installing Blueprint extension $THEME_INSTALL_ID..."
  (cd "$PANEL_DIR" && blueprint -install "$THEME_INSTALL_ID")
  verify_panel_build
  theme_is_installed "$THEME_INSTALL_ID" || {
    error "Blueprint did not report $THEME_INSTALL_ID as installed."
    return 1
  }
}

install_extension() {
  local destination

  prepare_theme_package
  destination="$PANEL_DIR/$THEME_INSTALL_ID.blueprint"
  if [ -L "$destination" ] || [ -d "$destination" ]; then
    error "Refusing to overwrite a symlink or directory: $destination"
    return 1
  fi
  backup_panel
  install_blueprint
  install_prepared_package
  success "$(theme_get "$THEME_ID" name 2>/dev/null || printf '%s' "$THEME_INSTALL_ID") installed."
}

# Update every installed theme that has a GitHub release in the catalogue.
update_themes() {
  local id installed=() backed_up=false updated=0

  blueprint_is_installed && mapfile -t installed < <(theme_installed_extensions)
  [ "${#installed[@]}" -gt 0 ] || {
    output "No Blueprint themes are installed."
    return 0
  }
  THEME_FILE="" THEME_SHA256="" THEME_VERSION=latest
  for id in "${installed[@]}"; do
    if ! theme_exists "$id" || [ "$(theme_get "$id" source)" != github ]; then
      output "$id: no automatic update source; install the new .blueprint file yourself."
      continue
    fi
    THEME_ID="$id"
    prepare_theme_package
    if cmp -s "$THEME_PACKAGE_FILE" "$PANEL_DIR/$id.blueprint"; then
      output "$id: already up to date."
    else
      [ "$backed_up" == true ] || backup_panel
      backed_up=true
      install_prepared_package
      updated=$((updated + 1))
    fi
    cleanup_theme_package
  done
  success "Theme update completed ($updated updated)."
}

install_blueprint_only() {
  backup_panel
  install_blueprint
  verify_panel_build
}

# `blueprint -upgrade` deletes the .blueprint directory and with it every
# installed extension, so they are installed again afterwards.
upgrade_blueprint() {
  local id installed=() missing=()

  blueprint_is_installed && mapfile -t installed < <(theme_installed_extensions)
  for id in "${installed[@]}"; do
    [ -f "$PANEL_DIR/$id.blueprint" ] || missing+=("$id")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    error "Updating Blueprint would remove these extensions for good: ${missing[*]}"
    output "Put their .blueprint files in $PANEL_DIR, or remove the extensions, and try again."
    return 1
  fi
  backup_panel
  install_blueprint
  output "Updating Blueprint framework..."
  (cd "$PANEL_DIR" && printf 'y\n' | blueprint -upgrade)
  if [ "${#installed[@]}" -gt 0 ]; then
    output "Installing the previous extensions again: ${installed[*]}"
    (cd "$PANEL_DIR" && blueprint -install "${installed[@]}")
    for id in "${installed[@]}"; do
      theme_is_installed "$id" || {
        error "Blueprint was updated, but $id could not be installed again."
        return 1
      }
    done
  fi
  # The update builds the frontend before the extensions are back. An extension
  # with components makes that build fail, and Blueprint then stops halfway
  # with the Panel in maintenance mode.
  if ! blueprint_is_installed; then
    output "Completing the interrupted Blueprint setup..."
    (cd "$PANEL_DIR" && printf 'y\n' | blueprint -rerun-install)
    blueprint_is_installed || {
      error "Blueprint did not finish its update. The Panel may still be in maintenance mode."
      return 1
    }
  fi
  verify_panel_build
  success "Blueprint update completed."
}

remove_extension() {
  valid_extension_id "$THEME_ID" || {
    error "Extension ID must contain lowercase letters only."
    return 1
  }
  backup_panel
  install_blueprint
  theme_is_installed "$THEME_ID" || {
    error "Extension is not installed: $THEME_ID"
    return 1
  }
  output "Removing Blueprint extension $THEME_ID..."
  (cd "$PANEL_DIR" && printf 'y\n' | blueprint -remove "$THEME_ID")
  theme_is_installed "$THEME_ID" && {
    error "Blueprint still reports $THEME_ID as installed."
    return 1
  }
  verify_panel_build
  success "Extension removed: $THEME_ID"
}

list_themes_and_status() {
  theme_print_catalog
  output "blueprint  Blueprint  framework (installable separately)"
  theme_print_status
}

main() {
  case "$THEME_ACTION" in
  install)
    validate_panel_for_themes
    if [ "$THEME_ID" == "blueprint" ]; then
      install_blueprint_only
    else
      install_extension
    fi
    ;;
  upgrade)
    validate_panel_for_themes
    upgrade_blueprint
    ;;
  update)
    validate_panel_for_themes
    update_themes
    ;;
  remove)
    validate_panel_for_themes
    remove_extension
    ;;
  backup)
    validate_panel_for_themes
    backup_panel
    ;;
  list)
    validate_panel_for_themes
    list_themes_and_status
    ;;
  *)
    error "Unknown theme action: $THEME_ACTION"
    return 1
    ;;
  esac
}

main
