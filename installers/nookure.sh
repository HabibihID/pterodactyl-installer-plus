#!/bin/bash

set -e -o pipefail

######################################################################################
#                                                                                    #
# Project 'pterodactyl-installer-plus'                                               #
#                                                                                    #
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
# This script is not associated with the official Pterodactyl Project.               #
#                                                                                    #
######################################################################################

fn_exists() { declare -F "$1" >/dev/null; }
if ! fn_exists lib_loaded; then
  # shellcheck source=lib/lib.sh
  source /tmp/lib.sh || source <(curl -sSL "$GITHUB_BASE_URL/$GITHUB_SOURCE"/lib/lib.sh)
  ! fn_exists lib_loaded && echo "* ERROR: Could not load lib script" && exit 1
fi

load_panel_backup_lib || {
  error "Could not load the shared panel backup library."
  exit 1
}

export PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
export BACKUP_DIR="${BACKUP_DIR:-/var/backups/pterodactyl-installer}"
export NOOKURE_VERSION="${NOOKURE_VERSION:-latest}"
export NOOKURE_SHA256="${NOOKURE_SHA256:-}"
export NOOKURE_PACKAGE_FILE="${NOOKURE_PACKAGE_FILE:-}"
export SKIP_BACKUP=false
export SKIP_DB_BACKUP="${SKIP_DB_BACKUP:-false}"
export NOOKURE_ALLOW_DOWNGRADE="${NOOKURE_ALLOW_DOWNGRADE:-false}"
export COMPOSER_ALLOW_SUPERUSER=1 # Composer otherwise waits for an answer while the Panel is down
export PANEL_BACKUP_PREFIX="nookure-panel"
export PANEL_BACKUP_DESCRIPTION="Mandatory Nookure Panel"

NOOKURE_ARCHIVE=""
NOOKURE_SOURCE_URL=""
NOOKURE_EXPECTED_SHA256=""
NOOKURE_PHP_BIN="${NOOKURE_PHP_BIN:-}"
NOOKURE_COMPOSER_BIN="${NOOKURE_COMPOSER_BIN:-}"
NOOKURE_PANEL_OWNER=""
NOOKURE_PANEL_GROUP=""
NOOKURE_MAINTENANCE_ENTERED=false

valid_nookure_version() {
  [[ "$1" == "latest" || "$1" =~ ^[A-Za-z0-9._-]+$ ]]
}

# Reads the version from a config/app.php on standard input.
parse_panel_version() {
  sed -nE "s/^[[:space:]]*'version'[[:space:]]*=>[[:space:]]*'([^']+)'.*/\1/p"
}

nookure_panel_version() {
  local app_php="$PANEL_DIR/config/app.php"
  [ -f "$app_php" ] || return 1
  parse_panel_version <"$app_php"
}

validate_nookure_panel() {
  local version

  if [ ! -d "$PANEL_DIR" ] || [ -L "$PANEL_DIR" ] ||
    [ ! -f "$PANEL_DIR/artisan" ] || [ ! -f "$PANEL_DIR/config/app.php" ]; then
    error "Pterodactyl Panel was not found at $PANEL_DIR."
    output "Nookure updates an existing Panel; install the Panel first or set PANEL_DIR."
    return 1
  fi

  version=$(nookure_panel_version || true)
  if [[ "$version" =~ ^2\. ]]; then
    error "Detected Pterodactyl Panel v$version. Nookure is based on Pterodactyl Panel v1."
    return 1
  fi
  if [[ ! "$version" =~ ^1\.[0-9]+\.[0-9]+$ ]]; then
    error "Could not confirm a supported Pterodactyl v1 version in $PANEL_DIR/config/app.php."
    return 1
  fi
  output "Detected Pterodactyl Panel v$version at $PANEL_DIR"
}

select_nookure_php() {
  local version major minor

  if [ -n "${NOOKURE_PHP_BIN:-}" ] && [ -x "$NOOKURE_PHP_BIN" ]; then
    :
  elif [ -n "${PHP_BIN:-}" ] && [ -x "$PHP_BIN" ]; then
    NOOKURE_PHP_BIN="$PHP_BIN"
  elif command -v php >/dev/null 2>&1; then
    NOOKURE_PHP_BIN=$(command -v php)
  else
    error "PHP 8.2 or newer is required for Nookure."
    return 1
  fi

  version=$("$NOOKURE_PHP_BIN" -r 'printf("%s", PHP_VERSION);' 2>/dev/null) || {
    error "Could not determine the PHP version using $NOOKURE_PHP_BIN."
    return 1
  }
  if [[ ! "$version" =~ ^([0-9]+)\.([0-9]+)(\.|$) ]]; then
    error "Could not parse the PHP version: $version"
    return 1
  fi
  major="${BASH_REMATCH[1]}"
  minor="${BASH_REMATCH[2]}"
  if ((major < 8 || (major == 8 && minor < 2))); then
    error "Nookure requires PHP 8.2 or newer; detected PHP $version."
    return 1
  fi
  output "Using PHP $version: $NOOKURE_PHP_BIN"
}

select_nookure_composer() {
  if [ -n "${NOOKURE_COMPOSER_BIN:-}" ] && [ -x "$NOOKURE_COMPOSER_BIN" ]; then
    :
  elif command -v composer >/dev/null 2>&1; then
    NOOKURE_COMPOSER_BIN=$(command -v composer)
  else
    error "Composer is required to update Nookure dependencies."
    output "Install Composer 2 and run this installer again."
    return 1
  fi
  output "Using Composer: $NOOKURE_COMPOSER_BIN"
}

verify_nookure_sha256() {
  local expected="$1" file="$2" actual

  [ -n "$expected" ] || {
    error "No SHA-256 digest was provided for the Nookure release asset."
    output "Use --nookure-sha256 or choose a release whose GitHub asset has a digest."
    return 1
  }
  [[ "$expected" =~ ^[[:xdigit:]]{64}$ ]] || {
    error "Nookure SHA-256 must contain exactly 64 hexadecimal characters."
    return 1
  }
  actual=$(sha256sum -- "$file" | awk '{print $1}')
  if [ "${actual,,}" != "${expected,,}" ]; then
    error "Nookure SHA-256 verification failed."
    output "Expected: $expected"
    output "Actual:   $actual"
    return 1
  fi
  output "Nookure SHA-256 verified."
}

validate_nookure_archive() {
  local listing entry component entry_type
  local components=()

  listing=$(tar -tzf "$1") || {
    error "The Nookure release is not a valid gzip-compressed tar archive."
    return 1
  }
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    case "$entry" in
    /* | *\\*)
      error "Unsafe path in Nookure archive: $entry"
      return 1
      ;;
    esac
    IFS='/' read -r -a components <<<"$entry"
    for component in "${components[@]}"; do
      if [ "$component" == ".." ]; then
        error "Unsafe path in Nookure archive: $entry"
        return 1
      fi
    done
  done <<<"$listing"

  while IFS= read -r entry; do
    entry_type="${entry:0:1}"
    case "$entry_type" in
    - | d) ;;
    *)
      error "Unsupported file type in Nookure archive: $entry"
      return 1
      ;;
    esac
  done < <(tar -tvzf "$1")

  # Not `tar | grep -q`: grep exits at the first match, tar then dies from
  # SIGPIPE and pipefail turns a valid archive into an error.
  grep -Exq '(\./)?artisan' <<<"$listing" || {
    error "The Nookure archive must contain a top-level artisan file."
    return 1
  }
}

# Nookure releases follow the official Panel with a delay. Replacing a newer
# Panel would also remove its security fixes.
check_nookure_downgrade() {
  local current target member answer

  current=$(nookure_panel_version)
  member=$(tar -tzf "$NOOKURE_ARCHIVE" | grep -Ex '(\./)?config/app\.php') || {
    warning "The Nookure archive does not state its Panel version."
    return 0
  }
  target=$(tar -xOzf "$NOOKURE_ARCHIVE" "$member" | parse_panel_version)
  output "Nookure is based on Panel v${target:-unknown}; installed is v$current."
  [[ "$target" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 0
  [ "$(printf '%s\n' "$current" "$target" | sort -V | tail -n 1)" != "$target" ] || return 0

  warning "This would downgrade the Panel from v$current to v$target and undo newer security fixes."
  [ "$NOOKURE_ALLOW_DOWNGRADE" != true ] || return 0
  if [ "${NOOKURE_NONINTERACTIVE:-false}" != true ]; then
    echo -n "* Downgrade anyway? (y/N): "
    read -r answer || answer=""
    is_yes "$answer" && return 0
  fi
  error "Nookure was not installed. Wait for a Nookure release based on v$current or newer."
  output "To accept the downgrade, use: bash install.sh --nookure --allow-downgrade"
  return 1
}

nookure_release_metadata() {
  local endpoint="$1" response tag url digest

  response=$(curl --proto '=https' --tlsv1.2 -fsSL --max-redirs 3 "$endpoint") || {
    error "Could not retrieve Nookure release metadata."
    return 1
  }
  tag=$(jq -er '.tag_name' <<<"$response") || {
    error "Nookure release metadata did not include a tag."
    return 1
  }
  url=$(jq -er '.assets[]? | select(.name == "panel.tar.gz") | .browser_download_url' <<<"$response" |
    head -n 1) || {
    error "Nookure release $tag does not contain panel.tar.gz."
    return 1
  }
  [[ "$url" =~ ^https://github\.com/Nookure/NookTheme/releases/download/[^/]+/panel\.tar\.gz$ ]] || {
    error "Nookure release returned an unexpected download URL."
    return 1
  }
  digest=$(jq -r '.assets[]? | select(.name == "panel.tar.gz") | (.digest // "")' <<<"$response" |
    head -n 1)
  digest="${digest#sha256:}"
  NOOKURE_SOURCE_URL="$url"
  NOOKURE_EXPECTED_SHA256="${NOOKURE_SHA256:-$digest}"
}

prepare_nookure_archive() {
  local endpoint

  if [ -n "$NOOKURE_PACKAGE_FILE" ]; then
    [ -f "$NOOKURE_PACKAGE_FILE" ] || {
      error "Nookure package file does not exist: $NOOKURE_PACKAGE_FILE"
      return 1
    }
    NOOKURE_ARCHIVE="$NOOKURE_PACKAGE_FILE"
    [ -z "$NOOKURE_SHA256" ] || verify_nookure_sha256 "$NOOKURE_SHA256" "$NOOKURE_ARCHIVE"
    validate_nookure_archive "$NOOKURE_ARCHIVE"
    return 0
  fi

  valid_nookure_version "$NOOKURE_VERSION" || {
    error "Invalid Nookure release: $NOOKURE_VERSION"
    return 1
  }
  ensure_jq
  if [ "$NOOKURE_VERSION" == "latest" ]; then
    endpoint="https://api.github.com/repos/Nookure/NookTheme/releases/latest"
  else
    endpoint="https://api.github.com/repos/Nookure/NookTheme/releases/tags/$NOOKURE_VERSION"
  fi
  nookure_release_metadata "$endpoint"
  NOOKURE_ARCHIVE=$(mktemp --tmpdir nookure-panel.XXXXXX.tar.gz)
  curl --proto '=https' --tlsv1.2 -fsSL --location --max-redirs 3 \
    -o "$NOOKURE_ARCHIVE" "$NOOKURE_SOURCE_URL"
  verify_nookure_sha256 "$NOOKURE_EXPECTED_SHA256" "$NOOKURE_ARCHIVE"
  validate_nookure_archive "$NOOKURE_ARCHIVE"
  output "Prepared Nookure release $NOOKURE_VERSION."
}

nookure_artisan() {
  (cd "$PANEL_DIR" && "$NOOKURE_PHP_BIN" artisan "$@")
}

nookure_enter_maintenance() {
  if [ -e "$PANEL_DIR/storage/framework/down" ]; then
    warning "Panel is already in maintenance mode; it will remain in that state."
    return 0
  fi
  output "Entering Panel maintenance mode..."
  nookure_artisan down
  NOOKURE_MAINTENANCE_ENTERED=true
}

nookure_exit_maintenance() {
  [ "$NOOKURE_MAINTENANCE_ENTERED" == true ] || return 0
  output "Leaving Panel maintenance mode..."
  nookure_artisan up
  NOOKURE_MAINTENANCE_ENTERED=false
}

nookure_extract_archive() {
  output "Installing the Nookure Panel files..."
  tar --extract --gzip --file="$NOOKURE_ARCHIVE" --directory="$PANEL_DIR" \
    --exclude='.env' --exclude='./.env' --no-same-owner --no-same-permissions
  [ -f "$PANEL_DIR/artisan" ] || {
    error "Nookure extraction did not leave a usable artisan file."
    return 1
  }
}

# Nookure overwrites the files that Blueprint patched and changes package.json.
# Forget the old Blueprint state, so that the next theme install sets it up from
# scratch instead of building against outdated node_modules.
nookure_reset_blueprint() {
  local db="$PANEL_DIR/.blueprint/extensions/blueprint/private/db" themes=""

  [ -f "$db/is_installed" ] || return 0
  [ ! -s "$db/installed_extensions" ] || themes=$(tr -d '|' <"$db/installed_extensions" | tr ',' ' ')
  rm -rf -- "$PANEL_DIR/node_modules"
  rm -f -- "$db/is_installed"
  : >"$db/installed_extensions"
  warning "Nookure replaced Blueprint. Install the themes again if you still want them: ${themes:-none}"
}

nookure_prepare_directories() {
  [ -d "$PANEL_DIR/storage" ] && chmod -R 755 "$PANEL_DIR/storage"
  [ -d "$PANEL_DIR/bootstrap/cache" ] && chmod -R 755 "$PANEL_DIR/bootstrap/cache"
}

nookure_panel_owner() {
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
  NOOKURE_PANEL_OWNER="$owner"
  NOOKURE_PANEL_GROUP="$group"
}

nookure_set_permissions() {
  nookure_panel_owner
  output "Setting Panel ownership to $NOOKURE_PANEL_OWNER:$NOOKURE_PANEL_GROUP..."
  chown -R "$NOOKURE_PANEL_OWNER:$NOOKURE_PANEL_GROUP" "$PANEL_DIR"
}

nookure_cleanup() {
  local status=$?

  if [ "$NOOKURE_MAINTENANCE_ENTERED" == true ]; then
    if (cd "$PANEL_DIR" && "$NOOKURE_PHP_BIN" artisan up); then
      output "Panel maintenance mode was restored after the failed update."
    else
      error "The update failed and the Panel could not leave maintenance mode."
    fi
  fi
  if [ -n "$NOOKURE_ARCHIVE" ] && [ "$NOOKURE_ARCHIVE" != "$NOOKURE_PACKAGE_FILE" ]; then
    rm -f -- "$NOOKURE_ARCHIVE"
  fi
  return "$status"
}
trap nookure_cleanup EXIT

main() {
  validate_nookure_panel
  select_nookure_php
  select_nookure_composer
  prepare_nookure_archive
  check_nookure_downgrade
  backup_panel
  nookure_enter_maintenance
  nookure_extract_archive
  nookure_reset_blueprint
  nookure_prepare_directories
  output "Updating Nookure Composer dependencies..."
  (cd "$PANEL_DIR" && "$NOOKURE_COMPOSER_BIN" install --no-dev --optimize-autoloader)
  nookure_artisan view:clear
  nookure_artisan config:clear
  nookure_artisan migrate --seed --force
  nookure_set_permissions
  nookure_artisan queue:restart
  nookure_exit_maintenance
  success "Nookure Panel update completed."
}

main
