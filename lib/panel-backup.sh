#!/bin/bash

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
# This script is not associated with the official Pterodactyl Project.               #
#                                                                                    #
######################################################################################

if [ "${PANEL_BACKUP_LIB_LOADED:-false}" == "true" ]; then
  return 0
fi
PANEL_BACKUP_LIB_LOADED=true

export BACKUP_DIR="${BACKUP_DIR:-/var/backups/pterodactyl-installer}"
export SKIP_BACKUP="${SKIP_BACKUP:-false}"
export SKIP_DB_BACKUP="${SKIP_DB_BACKUP:-false}"
export PANEL_BACKUP_PREFIX="${PANEL_BACKUP_PREFIX:-panel}"
export PANEL_BACKUP_DESCRIPTION="${PANEL_BACKUP_DESCRIPTION:-Panel}"

panel_backup_read_env() {
  local key="$1" file="$PANEL_DIR/.env" value
  [ -f "$file" ] || return 0
  value=$(sed -nE "s/^${key}=([^#]*)/\1/p" "$file" | head -n 1)
  value="${value%$'\r'}"
  value="${value#\"}"
  value="${value%\"}"
  value="${value#\'}"
  value="${value%\'}"
  printf '%s' "$value"
}

database_backup() {
  local dump_command database user password dump_file

  if [ "$SKIP_DB_BACKUP" == true ]; then
    output "Database backup skipped (SKIP_DB_BACKUP=true)."
    return 0
  fi
  if command -v mariadb-dump >/dev/null 2>&1; then
    dump_command="mariadb-dump"
  elif command -v mysqldump >/dev/null 2>&1; then
    dump_command="mysqldump"
  else
    warning "Neither mariadb-dump nor mysqldump is installed; panel archive was still created."
    return 0
  fi

  dump_file="$BACKUP_DIR/${PANEL_BACKUP_PREFIX}-db-$BACKUP_TIMESTAMP.sql"
  if "$dump_command" --all-databases --single-transaction --routines --events >"$dump_file" 2>/dev/null; then
    chmod 600 "$dump_file"
    output "Database dump created: $dump_file"
    return 0
  fi
  rm -f -- "$dump_file"

  database=$(panel_backup_read_env DB_DATABASE)
  user=$(panel_backup_read_env DB_USERNAME)
  password=$(panel_backup_read_env DB_PASSWORD)
  if [ -n "$database" ] && [ -n "$user" ]; then
    if MYSQL_PWD="$password" "$dump_command" -h 127.0.0.1 -u "$user" "$database" >"$dump_file" 2>/dev/null; then
      chmod 600 "$dump_file"
      output "Database dump created with panel credentials: $dump_file"
      return 0
    fi
  fi

  rm -f -- "$dump_file"
  warning "Could not create a database dump; continuing with the panel archive."
}

backup_panel() {
  local panel_size available_kb required_kb panel_parent panel_name
  local panel_real backup_real archive

  if [ "$SKIP_BACKUP" == true ]; then
    warning "Panel backup skipped (SKIP_BACKUP=true)."
    return 0
  fi
  [ -d "$PANEL_DIR" ] || {
    error "Panel directory does not exist: $PANEL_DIR"
    return 1
  }
  [ ! -L "$BACKUP_DIR" ] || {
    error "Refusing to use a symlink as the backup directory: $BACKUP_DIR"
    return 1
  }
  panel_real=$(realpath -m -- "$PANEL_DIR") || {
    error "Could not resolve the Panel directory: $PANEL_DIR"
    return 1
  }
  backup_real=$(realpath -m -- "$BACKUP_DIR") || {
    error "Could not resolve the backup directory: $BACKUP_DIR"
    return 1
  }
  if [ "$backup_real" == "$panel_real" ] || [[ "$backup_real" == "$panel_real/"* ]]; then
    error "The backup directory must not be inside the Panel directory."
    return 1
  fi

  mkdir -p "$BACKUP_DIR"
  chmod 700 "$BACKUP_DIR"
  panel_size=$(du -sk -x "$PANEL_DIR" 2>/dev/null | awk '{print $1}')
  available_kb=$(df -Pk "$BACKUP_DIR" | awk 'NR == 2 {print $4}')
  required_kb=$((panel_size + panel_size / 10 + 10240))
  if [[ "$panel_size" =~ ^[0-9]+$ && "$available_kb" =~ ^[0-9]+$ ]] &&
    [ "$available_kb" -lt "$required_kb" ]; then
    error "Not enough disk space for a panel backup (need about ${required_kb} KiB, have ${available_kb} KiB)."
    return 1
  fi

  BACKUP_TIMESTAMP=$(date -u +%Y%m%dT%H%M%SZ)
  panel_parent=$(dirname "$PANEL_DIR")
  panel_name=$(basename "$PANEL_DIR")
  archive="$BACKUP_DIR/${PANEL_BACKUP_PREFIX}-backup-$BACKUP_TIMESTAMP.tar.gz"
  tar -czf "$archive" -C "$panel_parent" \
    --exclude="$panel_name/node_modules" \
    --exclude="$panel_name/vendor" \
    --exclude="$panel_name/.git" \
    --exclude="$panel_name/storage/logs/*" \
    --exclude="$panel_name/storage/framework/cache/*" \
    --exclude="$panel_name/storage/framework/sessions/*" \
    --exclude="$panel_name/storage/framework/views/*" \
    "$panel_name"
  chmod 600 "$archive"
  output "$PANEL_BACKUP_DESCRIPTION backup created: $archive"
  database_backup
}
