#!/bin/bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
BIN="$TMP/bin"
PANEL="$TMP/panel"
BACKUPS="$TMP/backups"
BLUEPRINT_LOG="$TMP/blueprint.log"
NOOKURE_LOG="$TMP/nookure.log"

cleanup() {
  rm -rf "$TMP"
  rm -f /tmp/lib.sh /tmp/pterodactyl-themes-lib.sh /tmp/pterodactyl-panel-backup.sh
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

cat >"$BIN/nookure-php" <<'EOF'
#!/bin/bash
set -euo pipefail

if [ "${1:-}" == "-r" ]; then
  printf '8.3.0'
  exit 0
fi

[ "${1:-}" == "artisan" ] || exit 2
command="${2:-}"
printf 'php artisan %s\n' "$*" >>"$NOOKURE_LOG"
case "$command" in
down)
  mkdir -p "$PANEL_DIR/storage/framework"
  touch "$PANEL_DIR/storage/framework/down"
  ;;
up)
  rm -f "$PANEL_DIR/storage/framework/down"
  ;;
esac
EOF
chmod 755 "$BIN/nookure-php"

cat >"$BIN/composer" <<'EOF'
#!/bin/bash
set -euo pipefail

printf 'composer %s\n' "$*" >>"$NOOKURE_LOG"
if [ "${NOOKURE_FAIL_COMPOSER:-false}" == true ]; then
  exit 42
fi
EOF
chmod 755 "$BIN/composer"

cat >"$BIN/chown" <<'EOF'
#!/bin/bash
set -euo pipefail

printf 'chown %s\n' "$*" >>"$NOOKURE_LOG"
EOF
chmod 755 "$BIN/chown"

export NOOKURE_LOG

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

run_nookure_installer() {
  cp "$ROOT/lib/lib.sh" /tmp/lib.sh
  env PTERO_LOCAL_MODE=true PTERO_REPO_DIR="$ROOT" PANEL_DIR="$PANEL" \
    BACKUP_DIR="$BACKUPS" SKIP_DB_BACKUP=true NOOKURE_PHP_BIN="$BIN/nookure-php" \
    NOOKURE_COMPOSER_BIN="$BIN/composer" "$@" bash "$ROOT/installers/nookure.sh"
}

echo "Checking CLI help and catalogue..."
bash "$ROOT/install.sh" --help >"$TMP/help.txt"
assert_contains "installer+" "$TMP/help.txt"
assert_contains "--nookure" "$TMP/help.txt"
echo "Checking mandatory Nookure backup CLI guard..."
expect_failure bash "$ROOT/install.sh" --nookure --no-backup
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

echo "Checking Nookure Panel fork update..."
NOOKURE_SOURCE="$TMP/nookure-source"
NOOKURE_PACKAGE="$TMP/nookure-panel.tar.gz"
mkdir -p "$NOOKURE_SOURCE/storage/framework" "$NOOKURE_SOURCE/bootstrap/cache"
cat >"$NOOKURE_SOURCE/artisan" <<'EOF'
#!/bin/sh
exit 0
EOF
printf 'Nookure payload\n' >"$NOOKURE_SOURCE/nookure.txt"
(cd "$NOOKURE_SOURCE" && tar -czf "$NOOKURE_PACKAGE" artisan nookure.txt storage bootstrap)
NOOKURE_DIGEST=$(sha256sum "$NOOKURE_PACKAGE" | awk '{print $1}')
printf 'APP_KEY=keep-this-value\n' >"$PANEL/.env"
: >"$NOOKURE_LOG"
PANEL_DIR="$PANEL" BACKUP_DIR="$BACKUPS" SKIP_DB_BACKUP=true \
  NOOKURE_PACKAGE_FILE="$NOOKURE_PACKAGE" NOOKURE_SHA256="$NOOKURE_DIGEST" \
  NOOKURE_PHP_BIN="$BIN/nookure-php" NOOKURE_COMPOSER_BIN="$BIN/composer" \
  bash "$ROOT/install.sh" --nookure >"$TMP/nookure.txt"
assert_file "$PANEL/nookure.txt"
grep -Fq 'APP_KEY=keep-this-value' "$PANEL/.env" || fail "Nookure overwrote .env"
[ ! -e "$PANEL/storage/framework/down" ] || fail "Nookure left the panel in maintenance mode"
find "$BACKUPS" -maxdepth 1 -type f -name 'nookure-panel-backup-*.tar.gz' -print -quit | grep -q . ||
  fail "Nookure mandatory backup was not created"
assert_contains "php artisan artisan down" "$NOOKURE_LOG"
assert_contains "composer install --no-dev --optimize-autoloader" "$NOOKURE_LOG"
assert_contains "php artisan artisan queue:restart" "$NOOKURE_LOG"
assert_contains "php artisan artisan up" "$NOOKURE_LOG"

echo "Checking Nookure backup location guard..."
expect_failure run_nookure_installer BACKUP_DIR="$PANEL/backups" \
  NOOKURE_PACKAGE_FILE="$NOOKURE_PACKAGE" NOOKURE_SHA256="$NOOKURE_DIGEST"
[ ! -e "$PANEL/backups" ] || fail "Nookure created a backup inside the Panel"

echo "Checking Nookure maintenance restoration after a failed update..."
: >"$NOOKURE_LOG"
expect_failure run_nookure_installer NOOKURE_FAIL_COMPOSER=true \
  NOOKURE_PACKAGE_FILE="$NOOKURE_PACKAGE" NOOKURE_SHA256="$NOOKURE_DIGEST"
[ ! -e "$PANEL/storage/framework/down" ] ||
  fail "Nookure did not restore maintenance mode after failure"
assert_contains "php artisan artisan up" "$NOOKURE_LOG"

echo "Checking Nookure archive path validation..."
NOOKURE_BAD_PACKAGE="$TMP/nookure-unsafe.tar.gz"
python3 - "$NOOKURE_BAD_PACKAGE" <<'PY'
import io
import sys
import tarfile

with tarfile.open(sys.argv[1], "w:gz") as archive:
    for name, payload in (("artisan", b"#!/bin/sh\n"), ("../escape.txt", b"escape\n")):
        entry = tarfile.TarInfo(name)
        entry.size = len(payload)
        archive.addfile(entry, io.BytesIO(payload))
PY
NOOKURE_BAD_DIGEST=$(sha256sum "$NOOKURE_BAD_PACKAGE" | awk '{print $1}')
expect_failure run_nookure_installer NOOKURE_PACKAGE_FILE="$NOOKURE_BAD_PACKAGE" \
  NOOKURE_SHA256="$NOOKURE_BAD_DIGEST"

echo "Checking Nookure archive link validation..."
NOOKURE_LINK_PACKAGE="$TMP/nookure-link.tar.gz"
python3 - "$NOOKURE_LINK_PACKAGE" <<'PY'
import io
import sys
import tarfile

with tarfile.open(sys.argv[1], "w:gz") as archive:
    artisan = tarfile.TarInfo("artisan")
    artisan.size = 1
    archive.addfile(artisan, io.BytesIO(b"x"))
    link = tarfile.TarInfo("escape")
    link.type = tarfile.SYMTYPE
    link.linkname = "../../outside"
    archive.addfile(link)
PY
NOOKURE_LINK_DIGEST=$(sha256sum "$NOOKURE_LINK_PACKAGE" | awk '{print $1}')
expect_failure run_nookure_installer NOOKURE_PACKAGE_FILE="$NOOKURE_LINK_PACKAGE" \
  NOOKURE_SHA256="$NOOKURE_LINK_DIGEST"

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
expect_failure run_nookure_installer NOOKURE_PACKAGE_FILE="$NOOKURE_PACKAGE" \
  NOOKURE_SHA256="$NOOKURE_DIGEST"
expect_failure run_theme_installer THEME_ACTION=install THEME_ID=custom \
  THEME_FILE="$PACKAGE" SKIP_BACKUP=true

echo "All installer+ tests passed."
