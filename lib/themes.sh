#!/bin/bash

######################################################################################
#                                                                                    #
# Project 'pterodactyl-installer-plus'                                               #
#                                                                                    #
# Copyright (C) 2026, pterodactyl-installer-plus contributors                       #
# Based on pterodactyl-installer, Copyright (C) 2018 - 2026, Vilhelm Prytz          #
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
# This script is not associated with the official Pterodactyl Project.               #
#                                                                                    #
######################################################################################

# Theme catalogue and shared helpers. Sourced after lib/lib.sh.

if [ "${THEMES_LIB_LOADED:-false}" == "true" ]; then
  return 0
fi
THEMES_LIB_LOADED=true

export PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"

# Catalogue columns (pipe separated):
#   id|name|kind|source|repo|asset|version|url|sha256|vendor|description
#
# kind:   paid  -> requires a purchased or manually downloaded .blueprint file
#         free  -> open-source theme with a pinned GitHub release asset
# source: user   -> THEME_FILE (path or URL) must be supplied
#         github -> downloaded from the pinned release URL (or THEME_VERSION)
#
# The pinned versions and SHA-256 sums were verified against the upstream
# GitHub releases on 2026-12-27. Use THEME_VERSION=latest for newer releases.
THEME_CATALOG='nebula|Nebula|paid|user|prplwtf/Nebula|nebula.blueprint|2.2-3|||https://www.sourcexchange.net/products/nebula|Premium Blueprint theme by Emma with a full in-panel designer. Requires your own purchased nebula.blueprint file.
darkenate|Darkenate|free|github|blueprint-community/extension-darkenate|darkenate.blueprint|v2.0.3|https://github.com/blueprint-community/extension-darkenate/releases/download/v2.0.3/darkenate.blueprint|4df955f057ab65e7bbae95773cd8f1185cd532d7dc4f4b738f5861c2a75d6508|https://github.com/blueprint-community/extension-darkenate|Dark theme for the client area and admin area. The project is archived and gets no further updates.
lumen|Lumen|free|github|luminare-dev/lumen-pterodactyl-theme|lumen.blueprint|v0.1.0|https://github.com/luminare-dev/lumen-pterodactyl-theme/releases/download/v0.1.0/lumen.blueprint|d729284900d9d9a4707e38f3d9a4389747d55fc43155477ece7457f46c51ade0|https://github.com/luminare-dev/lumen-pterodactyl-theme|Modern light and dark theme with a live customizer in the admin area.
lutheme|Lutheme|free|github|lucas11222/lutheme|lutheme.blueprint|1.4|https://github.com/lucas11222/lutheme/releases/download/1.4/lutheme.blueprint|4b3482dd60b6730c2ec36539499697cdc9e4185e2ed5ceb6f2825eb58986ba23|https://github.com/lucas11222/lutheme|Lightweight Blueprint theme.
techtyl|Techtyl|free|github|theredstonee/Techtyl|techtyl.blueprint|v1.2.2|https://github.com/theredstonee/Techtyl/releases/download/v1.2.2/techtyl.blueprint|d88e002358ced743b6a110d9a435e13925abb2309e2637ca00954359fa70c6f1|https://github.com/theredstonee/Techtyl|Theme with a live designer and optional modules (tickets, billing, accounts, server tools, AI assistant).
abysspurple|Abyss Purple|free|github|fernsehheft/Abyss-Purple|abysspurple.blueprint|1.0|https://github.com/fernsehheft/Abyss-Purple/releases/download/1.0/abysspurple.blueprint|9d686c9f06233982c5b8bf8790edd4bb9e8869ad51e9802e7d72ada30c50ffcb|https://github.com/fernsehheft/Abyss-Purple|Dark purple theme for the client area and admin area.
emeraldabyss|Emerald Abyss|free|github|fernsehheft/Emerald-Abyss|emeraldabyss.blueprint|1.0|https://github.com/fernsehheft/Emerald-Abyss/releases/download/1.0/emeraldabyss.blueprint|00575711539b89e6d2ea2cffc1aaadc0f27255dfd13dc5b206729f4c107a581c|https://github.com/fernsehheft/Emerald-Abyss|Green variant of Abyss Purple.
crimsonabyss|Crimson Abyss|free|github|fernsehheft/Crimson-Abyss|crimsonabyss.blueprint|1.0|https://github.com/fernsehheft/Crimson-Abyss/releases/download/1.0/crimsonabyss.blueprint|66da0bb75f61e52188f2fad61f839322bcc94dce80273bf78e18106799c80617|https://github.com/fernsehheft/Crimson-Abyss|Red variant of Abyss Purple.
amberabyss|Amber Abyss|free|github|fernsehheft/Amber-Abyss|amberabyss.blueprint|1.0|https://github.com/fernsehheft/Amber-Abyss/releases/download/1.0/amberabyss.blueprint|9420cdd8818bf2200fe5c32f96c6d4c9c5742c4d4e1cde061f18575cf79a1ba0|https://github.com/fernsehheft/Amber-Abyss|Amber variant of Abyss Purple.
neverpanel|NeverPanel|free|github|fl0r1ch/NeverPanel-Admin-Blueprint|neverpanel.blueprint|1.0.0|https://github.com/fl0r1ch/NeverPanel-Admin-Blueprint/releases/download/1.0.0/neverpanel.blueprint|0286e2d0329073f095f46293415ba64dcd3d34783f9fcf186906d93f4718a157|https://github.com/fl0r1ch/NeverPanel-Admin-Blueprint|Dark purple theme for the admin area only.'

theme_ids() {
  cut -d'|' -f1 <<<"$THEME_CATALOG"
}

theme_exists() {
  local id="$1" c_id c_name c_kind c_source c_repo c_asset c_version c_url c_sha c_vendor c_desc
  while IFS='|' read -r c_id c_name c_kind c_source c_repo c_asset c_version c_url c_sha c_vendor c_desc; do
    [ "$c_id" == "$id" ] && return 0
  done <<<"$THEME_CATALOG"
  return 1
}

# theme_get <id> <field>
# field: id|name|kind|source|repo|asset|version|url|sha256|vendor|description
theme_get() {
  local id="$1" field="$2"
  local c_id c_name c_kind c_source c_repo c_asset c_version c_url c_sha c_vendor c_desc
  while IFS='|' read -r c_id c_name c_kind c_source c_repo c_asset c_version c_url c_sha c_vendor c_desc; do
    [ "$c_id" == "$id" ] || continue
    case "$field" in
    id) printf '%s\n' "$c_id" ;;
    name) printf '%s\n' "$c_name" ;;
    kind) printf '%s\n' "$c_kind" ;;
    source) printf '%s\n' "$c_source" ;;
    repo) printf '%s\n' "$c_repo" ;;
    asset) printf '%s\n' "$c_asset" ;;
    version) printf '%s\n' "$c_version" ;;
    url) printf '%s\n' "$c_url" ;;
    sha256) printf '%s\n' "$c_sha" ;;
    vendor) printf '%s\n' "$c_vendor" ;;
    description) printf '%s\n' "$c_desc" ;;
    *)
      error "Unknown theme field: $field"
      return 1
      ;;
    esac
    return 0
  done <<<"$THEME_CATALOG"
  return 1
}

theme_print_catalog() {
  local id name kind version description suffix
  for id in $(theme_ids); do
    name=$(theme_get "$id" name)
    kind=$(theme_get "$id" kind)
    version=$(theme_get "$id" version)
    description=$(theme_get "$id" description)
    if [ "$kind" == "paid" ]; then
      suffix="(paid, bring your own purchased .blueprint)"
    else
      suffix="(free, pinned $version)"
    fi
    output "$(printf '%-13s %-14s %s' "$id" "$name" "$suffix")"
    output "              $description"
  done
  output "nookure       Nookure        (free, replaces the whole Panel)"
  output "              Panel fork with its own design. Removes installed Blueprint themes."
  output "custom        Custom         (install any .blueprint file you provide)"
}

blueprint_is_installed() {
  [ -f "$PANEL_DIR/.blueprint/extensions/blueprint/private/db/is_installed" ] && command -v blueprint >/dev/null 2>&1
}

# Read the panel version from config/app.php (the release tarball stores it there).
get_panel_version() {
  local app_php="$PANEL_DIR/config/app.php"
  [ -f "$app_php" ] || return 1
  sed -nE "s/^[[:space:]]*'version'[[:space:]]*=>[[:space:]]*'([^']+)'.*/\1/p" "$app_php" | head -n 1
}

# Returns 0 when the panel is a supported Pterodactyl v1.x installation.
validate_panel_for_themes() {
  local version major
  if [ ! -d "$PANEL_DIR" ] || [ ! -f "$PANEL_DIR/artisan" ] || [ ! -f "$PANEL_DIR/config/app.php" ]; then
    error "Pterodactyl Panel was not found at $PANEL_DIR."
    output "Install the panel first, or point PANEL_DIR at your panel directory."
    return 1
  fi

  version=$(get_panel_version || true)
  if [[ "$version" =~ ^([0-9]+)\. ]]; then
    major="${BASH_REMATCH[1]}"
    if [ "$major" != "1" ]; then
      error "Detected Pterodactyl Panel v$version. Blueprint themes (Nebula, Darkenate, Lumen, ...) require Pterodactyl v1.x."
      output "Pterodactyl v2 has a different frontend and Blueprint is not compatible with it."
      return 1
    fi
    output "Detected Pterodactyl Panel v$version at $PANEL_DIR"
    if [ "$(printf '%s\n' "1.15.1" "$version" | sort -V | tail -n 1)" != "1.15.1" ]; then
      warning "Blueprint beta-2026-08 is tested up to Pterodactyl v1.15.1, but this panel is v$version. If the frontend build fails, update Blueprint first."
    fi
  else
    warning "Could not detect a numeric Pterodactyl version (got '${version:-unknown}'). Continuing assuming v1.x."
  fi
  return 0
}

# Print installed Blueprint extension identifiers, one per line.
theme_installed_extensions() {
  local db="$PANEL_DIR/.blueprint/extensions/blueprint/private/db/installed_extensions"
  [ -f "$db" ] || return 0
  tr '|' '\n' <"$db" | tr ',' '\n' | sed '/^[[:space:]]*$/d' | sort -u
}

theme_is_installed() {
  local id="$1"
  local db="$PANEL_DIR/.blueprint/extensions/blueprint/private/db/installed_extensions"
  [[ "$id" =~ ^[a-z]+$ ]] || return 1
  [ -f "$db" ] || return 1
  grep -q "|$id," "$db"
}

# Print a short status block (panel, Blueprint, installed extensions).
theme_print_status() {
  local version
  version=$(get_panel_version || true)
  output "Panel directory : $PANEL_DIR"
  output "Panel version   : ${version:-unknown}"
  if blueprint_is_installed; then
    output "Blueprint       : installed"
  else
    output "Blueprint       : not installed"
  fi
  if blueprint_is_installed; then
    local installed=()
    mapfile -t installed < <(theme_installed_extensions)
    if [ "${#installed[@]}" -gt 0 ]; then
      output "Installed       : ${installed[*]}"
    else
      output "Installed       : none"
    fi
  fi
}
