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

run_theme_action() {
  export THEME_ACTION="$1"
  run_installer "themes"
}

confirm() {
  local prompt="$1" answer
  echo -n "* $prompt (y/N): "
  read -r answer || answer=""
  is_yes "$answer"
}

install_catalog_theme() {
  local id="$1" name version file

  name=$(theme_get "$id" name)
  version=$(theme_get "$id" version)
  export THEME_ID="$id"
  export THEME_FILE=""
  export THEME_VERSION=""
  export THEME_SHA256=""

  if [ "$id" == "nebula" ]; then
    output "Nebula is a paid Blueprint theme; this installer does not pirate or bundle it."
    output "Purchase: https://www.sourcexchange.net/products/nebula"
    output "Alternative marketplace: https://builtbybit.com/resources/nebula.32442"
    echo -n "* Path or HTTPS URL to your purchased nebula.blueprint: "
    read -r file || file=""
    [ -n "$file" ] || {
      error "A purchased Nebula .blueprint file is required."
      return 1
    }
    export THEME_FILE="$file"
  else
    echo -n "* Version for $name (enter for pinned $version, or type latest/tag): "
    read -r version || version=""
    [ -z "$version" ] || export THEME_VERSION="$version"
  fi

  if ! confirm "Install $name"; then
    output "Theme installation cancelled."
    return 0
  fi
  run_theme_action install
}

install_custom_theme() {
  local file

  export THEME_ID=custom
  echo -n "* Path or HTTPS URL to the .blueprint file: "
  read -r file || file=""
  [ -n "$file" ] || {
    error "A .blueprint file is required."
    return 1
  }
  export THEME_FILE="$file"
  if confirm "Install this custom Blueprint extension"; then
    run_theme_action install
  else
    output "Theme installation cancelled."
  fi
}

remove_theme() {
  local id

  echo -n "* Extension ID to remove (lowercase letters only): "
  read -r id || id=""
  [ -n "$id" ] || {
    error "An extension ID is required."
    return 1
  }
  export THEME_ID="$id"
  if confirm "Remove extension $id"; then
    run_theme_action remove
  else
    output "Extension removal cancelled."
  fi
}

update_blueprint() {
  if confirm "Update the Blueprint framework and install the current themes again"; then
    run_theme_action upgrade
  fi
}

update_themes() {
  if confirm "Update all installed themes to their latest release"; then
    run_theme_action update
  fi
}

install_blueprint_only() {
  export THEME_ID=blueprint
  if confirm "Install Blueprint framework"; then
    run_theme_action install
  fi
}

# The catalogue themes come first; the other entries follow.
labels=()
actions=()
build_menu() {
  local id suffix
  for id in $(theme_ids); do
    suffix=""
    [ "$(theme_get "$id" kind)" != paid ] || suffix=" (paid; provide purchased .blueprint)"
    labels+=("Install $(theme_get "$id" name)$suffix")
    actions+=("install_catalog_theme $id")
  done
  labels+=("Install Nookure (free; replaces the whole Panel)")
  actions+=("run_ui nookure")
  labels+=("Install a custom .blueprint extension")
  actions+=("install_custom_theme")
  labels+=("Update installed themes")
  actions+=("update_themes")
  labels+=("Remove an installed extension")
  actions+=("remove_theme")
  labels+=("Show catalogue and installed extensions")
  actions+=("run_theme_action list")
  labels+=("Install Blueprint only")
  actions+=("install_blueprint_only")
  labels+=("Update Blueprint framework (keeps installed themes)")
  actions+=("update_blueprint")
  labels+=("Back up the panel now")
  actions+=("run_theme_action backup")
}

show_menu() {
  local i
  print_brake 70
  output "Theme manager (Blueprint / Pterodactyl v1.x)"
  for i in "${!labels[@]}"; do
    output "[$((i + 1))] ${labels[$i]}"
  done
  output "[0] Exit"
  print_brake 70
}

main() {
  local choice
  local action=()

  if [ "${THEME_NONINTERACTIVE:-false}" == true ]; then
    run_theme_action "${THEME_ACTION:-install}"
    return
  fi

  build_menu
  while true; do
    show_menu
    echo -n "* Input 0-${#labels[@]}: "
    read -r choice || choice=""
    [ -n "$choice" ] && [ "$choice" != 0 ] || return 0
    if [[ ! "$choice" =~ ^[1-9][0-9]?$ ]] || ((choice > ${#labels[@]})); then
      error "Invalid theme menu option."
      continue
    fi
    read -r -a action <<<"${actions[$((choice - 1))]}"
    "${action[@]}" || error "The action did not complete. Returning to the theme menu."
  done
}

main
