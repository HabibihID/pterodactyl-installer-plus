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
# This script is not associated with the official Pterodactyl Project.               #
#                                                                                    #
######################################################################################

fn_exists() { declare -F "$1" >/dev/null; }
if ! fn_exists lib_loaded; then
  # shellcheck source=lib/lib.sh
  source /tmp/lib.sh || source <(curl -sSL "$GITHUB_BASE_URL/$GITHUB_SOURCE"/lib/lib.sh)
  ! fn_exists lib_loaded && echo "* ERROR: Could not load lib script" && exit 1
fi

main() {
  local version

  if [ "${NOOKURE_NONINTERACTIVE:-false}" == true ]; then
    run_installer "nookure"
    return
  fi

  print_brake 70
  output "Nookure Panel fork updater"
  output "Nookure is a full Pterodactyl Panel fork, not a Blueprint extension."
  output "The updater always creates a Panel backup before changing files."
  output "Official source: https://github.com/Nookure/NookTheme"
  print_brake 70
  echo -n "* Nookure release (latest or tag) [latest]: "
  read -r version || version=""
  export NOOKURE_VERSION="${version:-latest}"

  echo -n "* Continue with the Nookure Panel update? (y/N): "
  read -r CONFIRM || CONFIRM=""
  if is_yes "$CONFIRM"; then
    run_installer "nookure"
  else
    error "Nookure update aborted."
  fi
}

main
