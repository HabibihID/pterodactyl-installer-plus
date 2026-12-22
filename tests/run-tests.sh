#!/bin/bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
BIN="$TMP/bin"
PANEL="$TMP/panel"
BACKUPS="$TMP/backups"
BLUEPRINT_LOG="$TMP/blueprint.log"

cleanup() {
  rm -rf "$TMP"
  rm -f /tmp/lib.sh /tmp/pterodactyl-themes-lib.sh
}
trap cleanup EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local needle="$1" file="$2"
  grep -Fq -- "$needle" "$file" || fail "Expected '$needle' in $file"
}

assert_file() {
  [ -f "$1" ] || fail "Expected file $1"
}

expect_failure() {
  if "$@"; then
    fail "Expected command to fail: $*"
  fi
}

mkdir -p "$BIN" "$PANEL/config" "$PANEL/.blueprint/extensions/blueprint/private/db"
chmod 700 "$TMP"
touch "$PANEL/artisan"
cat >"$PANEL/config/app.php" <<'EOF'
<?php
return [
    'version' => '1.15.1',
];
EOF
touch "$PANEL/.blueprint/extensions/blueprint/private/db/is_installed"
printf '|blueprint,' >"$PANEL/.blueprint/extensions/blueprint/private/db/installed_extensions"

cat >"$BIN/blueprint" <<'EOF'
#!/bin/bash
set -euo pipefail

printf '%s\n' "$*" >>"$BLUEPRINT_LOG"
db="$PANEL_DIR/.blueprint/extensions/blueprint/private/db/installed_extensions"
case "${1:-}" in
-install)
  id="${2:-}"
  grep -Fq "|$id," "$db" || printf '|%s,' "$id" >>"$db"
  ;;
-remove)
  id="${2:-}"
  sed -i "s/|$id,//g" "$db"
  ;;
-upgrade)
  ;;
*)
  echo "unknown mock Blueprint command" >&2
  exit 2
  ;;
esac
EOF
chmod 755 "$BIN/blueprint"
export BLUEPRINT_LOG PANEL_DIR="$PANEL" PATH="$BIN:$PATH"

make_package() {
  local package="$1" identifier="$2" directory
  directory="$TMP/package-$identifier"
  mkdir -p "$directory"
  cat >"$directory/conf.yml" <<EOF
info:
  name: "$identifier"
  identifier: "$identifier"
  version: "1.0.0"
EOF
  printf 'theme payload\n' >"$directory/payload.txt"
  (cd "$directory" && zip -q -r "$package" conf.yml payload.txt)
}

run_theme_installer() {
  cp "$ROOT/lib/lib.sh" /tmp/lib.sh
  env PTERO_LOCAL_MODE=true PTERO_REPO_DIR="$ROOT" PANEL_DIR="$PANEL" \
    SKIP_DB_BACKUP=true "$@" bash "$ROOT/installers/themes.sh"
}

echo "Checking CLI help and catalogue..."
bash "$ROOT/install.sh" --help >"$TMP/help.txt"
assert_contains "installer+" "$TMP/help.txt"
bash "$ROOT/install.sh" --list-themes >"$TMP/catalogue.txt"
assert_contains "nebula" "$TMP/catalogue.txt"
assert_contains "custom" "$TMP/catalogue.txt"

echo "Checking non-interactive custom theme installation..."
PACKAGE="$TMP/custom.blueprint"
make_package "$PACKAGE" customtheme
bash "$ROOT/install.sh" --theme custom --theme-file "$PACKAGE" --no-backup >"$TMP/install.txt"
grep -Fq '|customtheme,' "$PANEL/.blueprint/extensions/blueprint/private/db/installed_extensions" ||
  fail "Custom extension was not installed"
assert_file "$PANEL/customtheme.blueprint"
assert_contains "-install customtheme" "$BLUEPRINT_LOG"

echo "Checking extension destination symlink protection..."
rm -f "$PANEL/customtheme.blueprint"
ln -s "$TMP/should-not-be-written" "$PANEL/customtheme.blueprint"
expect_failure run_theme_installer THEME_ACTION=install THEME_ID=custom \
  THEME_FILE="$PACKAGE" SKIP_BACKUP=true
[ ! -e "$TMP/should-not-be-written" ] || fail "Symlink target was overwritten"
rm -f "$PANEL/customtheme.blueprint"

echo "Checking private theme URL protection..."
expect_failure run_theme_installer THEME_ACTION=install THEME_ID=custom \
  THEME_FILE=https://127.0.0.1/theme.blueprint SKIP_BACKUP=true

echo "Checking extension removal..."
run_theme_installer THEME_ACTION=remove THEME_ID=customtheme SKIP_BACKUP=true
grep -Fq '|customtheme,' "$PANEL/.blueprint/extensions/blueprint/private/db/installed_extensions" &&
  fail "Custom extension was not removed"

echo "Checking Blueprint-only update action..."
run_theme_installer THEME_ACTION=upgrade >"$TMP/upgrade.txt"
assert_contains "-upgrade" "$BLUEPRINT_LOG"

echo "Checking backup action..."
run_theme_installer THEME_ACTION=backup BACKUP_DIR="$BACKUPS" >"$TMP/backup.txt"
find "$BACKUPS" -maxdepth 1 -type f -name 'panel-backup-*.tar.gz' -print -quit | grep -q . ||
  fail "Panel backup archive was not created"

echo "Checking paid Nebula requires a user-supplied file..."
expect_failure run_theme_installer THEME_ACTION=install THEME_ID=nebula SKIP_BACKUP=true

echo "Checking unsafe archive paths are rejected..."
BAD_PACKAGE="$TMP/unsafe.blueprint"
mkdir -p "$TMP/unsafe"
cat >"$TMP/unsafe/conf.yml" <<'EOF'
info:
  name: "unsafe"
  identifier: "unsafe"
EOF
printf 'escape\n' >"$TMP/escape.txt"
(cd "$TMP/unsafe" && zip -q "$BAD_PACKAGE" conf.yml ../escape.txt)
expect_failure run_theme_installer THEME_ACTION=install THEME_ID=custom \
  THEME_FILE="$BAD_PACKAGE" SKIP_BACKUP=true

echo "Checking Pterodactyl v2 is rejected for Blueprint themes..."
sed -i "s/1.15.1/2.0.0/" "$PANEL/config/app.php"
expect_failure run_theme_installer THEME_ACTION=install THEME_ID=custom \
  THEME_FILE="$PACKAGE" SKIP_BACKUP=true

echo "All installer+ tests passed."
