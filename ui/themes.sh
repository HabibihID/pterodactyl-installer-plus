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

show_menu() {
  print_brake 70
  output "Theme manager (Blueprint / Pterodactyl v1.x)"
  output "[1] Install Nebula (paid; provide purchased .blueprint)"
  output "[2] Install Darkenate"
  output "[3] Install Lumen"
  output "[4] Install Lutheme"
  output "[5] Install Techtyl"
  output "[6] Install a custom .blueprint extension"
  output "[7] Install/update Blueprint only"
  output "[8] Show catalogue and installed extensions"
  output "[9] Update Blueprint framework"
  output "[10] Back up the panel now"
  output "[11] Remove an installed extension"
  output "[0] Exit"
  print_brake 70
}

main() {
  local choice

  if [ "${THEME_NONINTERACTIVE:-false}" == true ]; then
    run_theme_action "${THEME_ACTION:-install}"
    return
  fi

  while true; do
    show_menu
    echo -n "* Input 0-11: "
    read -r choice || choice=""
    case "$choice" in
    0 | "")
      return 0
      ;;
    1)
      install_catalog_theme nebula
      ;;
    2)
      install_catalog_theme darkenate
      ;;
    3)
      install_catalog_theme lumen
      ;;
    4)
      install_catalog_theme lutheme
      ;;
    5)
      install_catalog_theme techtyl
      ;;
    6)
      install_custom_theme
      ;;
    7)
      export THEME_ID=blueprint
      if confirm "Install Blueprint framework"; then
        run_theme_action install
      fi
      ;;
    8)
      run_theme_action list
      ;;
    9)
      if confirm "Update the Blueprint framework"; then
        run_theme_action upgrade
      fi
      ;;
    10)
      run_theme_action backup
      ;;
    11)
      remove_theme
      ;;
    *)
      error "Invalid theme menu option."
      ;;
    esac
  done
}

main
