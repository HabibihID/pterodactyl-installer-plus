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

# Failures stay visible when a check redirects its own output.
exec 9>&2
fail() {
  echo "FAIL: $*" >&9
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
: >"$PANEL/.blueprint/extensions/blueprint/private/db/installed_extensions"

mkdir -p "$PANEL/public/assets"
printf '{"main.js":{"src":"/assets/bundle.js"}}' >"$PANEL/public/assets/manifest.json"

# A Nookure update resets Blueprint; later theme tests need it installed again.
reinstall_blueprint_fixture() {
  touch "$PANEL/.blueprint/extensions/blueprint/private/db/is_installed"
}

cat >"$BIN/blueprint" <<'EOF'
#!/bin/bash
set -euo pipefail

printf '%s\n' "$*" >>"$BLUEPRINT_LOG"
db="$PANEL_DIR/.blueprint/extensions/blueprint/private/db/installed_extensions"
# Like the real command: a failed webpack build leaves no manifest but exits 0.
[ "${BLUEPRINT_FAIL_BUILD:-false}" != true ] || rm -f "$PANEL_DIR/public/assets/manifest.json"
case "${1:-}" in
-install)
  shift
  for id; do
    [ -f "$PANEL_DIR/$id.blueprint" ] || exit 3
    grep -Fq "|$id," "$db" || printf '|%s,' "$id" >>"$db"
  done
  ;;
-remove)
  id="${2:-}"
  sed -i "s/|$id,//g" "$db"
  ;;
-upgrade)
  # The real command runs `rm -rf .blueprint`, which forgets every extension.
  : >"$db"
  # An extension with components breaks the build in the middle of the update.
  # Blueprint then stops early: maintenance mode stays on, is_installed is gone.
  if [ "${BLUEPRINT_INTERRUPT_UPGRADE:-false}" == true ]; then
    rm -f "${db%/*}/is_installed"
    mkdir -p "$PANEL_DIR/storage/framework"
    touch "$PANEL_DIR/storage/framework/down"
  fi
  ;;
-rerun-install)
  touch "${db%/*}/is_installed"
  rm -f "$PANEL_DIR/storage/framework/down"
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
printf 'composer superuser=%s\n' "${COMPOSER_ALLOW_SUPERUSER:-unset}" >>"$NOOKURE_LOG"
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
grep -iq nebula "$TMP/catalogue.txt" && fail "Nebula is still in the catalogue"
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
[ -n "$(find "$BACKUPS" -maxdepth 1 -type f -name 'panel-backup-*.tar.gz' -print -quit)" ] ||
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
[ -n "$(find "$BACKUPS" -maxdepth 1 -type f -name 'nookure-panel-backup-*.tar.gz' -print -quit)" ] ||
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

echo "Checking unknown theme IDs are rejected..."
expect_failure run_theme_installer THEME_ACTION=install THEME_ID=nebula SKIP_BACKUP=true >"$TMP/out.txt" 2>&1
assert_contains "Unknown theme ID: nebula" "$TMP/out.txt"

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

# ---------------- Regression tests ---------------- #

DB="$PANEL/.blueprint/extensions/blueprint/private/db/installed_extensions"

echo "Checking archives with a long file list are accepted..."
# The listing must exceed the 64 KiB pipe buffer, like the real Nookure release.
LONG="$TMP/long"
mkdir -p "$LONG/config" "$LONG/zz"
printf '#!/bin/sh\n' >"$LONG/artisan"
printf "<?php\nreturn [\n    'version' => '1.15.1',\n];\n" >"$LONG/config/app.php"
printf 'info:\n  name: "longtheme"\n  identifier: "longtheme"\n' >"$LONG/conf.yml"
(cd "$LONG/zz" && seq -f 'a-rather-long-file-name-to-fill-the-pipe-buffer-%05g' 1 2500 | xargs touch)
(cd "$LONG" && tar -czf "$TMP/long.tar.gz" artisan config zz && zip -q -r "$TMP/long.blueprint" conf.yml zz)
run_nookure_installer NOOKURE_PACKAGE_FILE="$TMP/long.tar.gz" >"$TMP/out.txt" 2>&1 ||
  fail "Nookure rejected a valid archive: $(tail -n 5 "$TMP/out.txt")"
rm -rf "$PANEL/zz"
reinstall_blueprint_fixture
run_theme_installer THEME_ACTION=install THEME_ID=custom THEME_FILE="$TMP/long.blueprint" \
  SKIP_BACKUP=true >"$TMP/out.txt" 2>&1 ||
  fail "The theme installer rejected a valid archive: $(tail -n 5 "$TMP/out.txt")"

echo "Checking Composer never prompts about running as root..."
assert_contains "composer superuser=1" "$NOOKURE_LOG"

echo "Checking Nookure does not silently downgrade the Panel..."
sed -i "s/'version' => '[^']*'/'version' => '1.15.9'/" "$PANEL/config/app.php"
: >"$NOOKURE_LOG"
expect_failure run_nookure_installer NOOKURE_NONINTERACTIVE=true \
  NOOKURE_PACKAGE_FILE="$TMP/long.tar.gz" >"$TMP/out.txt" 2>&1
assert_contains "1.15.9" "$PANEL/config/app.php"
[ ! -s "$NOOKURE_LOG" ] || fail "The Panel was touched before the downgrade check"
bash "$ROOT/install.sh" --nookure --help >/dev/null
env PANEL_DIR="$PANEL" BACKUP_DIR="$BACKUPS" SKIP_DB_BACKUP=true NOOKURE_PACKAGE_FILE="$TMP/long.tar.gz" \
  NOOKURE_PHP_BIN="$BIN/nookure-php" NOOKURE_COMPOSER_BIN="$BIN/composer" \
  bash "$ROOT/install.sh" --nookure --allow-downgrade >"$TMP/out.txt" 2>&1 ||
  fail "--allow-downgrade did not work: $(tail -n 5 "$TMP/out.txt")"
assert_contains "1.15.1" "$PANEL/config/app.php"

echo "Checking Nookure resets the Blueprint files it overwrites..."
reinstall_blueprint_fixture
printf '|longtheme,' >"$DB"
mkdir -p "$PANEL/node_modules/stale"
run_nookure_installer NOOKURE_PACKAGE_FILE="$TMP/long.tar.gz" >"$TMP/out.txt" 2>&1
[ ! -e "$PANEL/node_modules/stale" ] || fail "Stale node_modules would break the next theme build"
[ ! -e "$PANEL/.blueprint/extensions/blueprint/private/db/is_installed" ] ||
  fail "Blueprint is still marked as installed after Nookure replaced it"
assert_contains "longtheme" "$TMP/out.txt"
rm -rf "$PANEL/zz"
reinstall_blueprint_fixture

echo "Checking a failed frontend build is not reported as success..."
cp "$PANEL/public/assets/manifest.json" "$TMP/manifest.json"
expect_failure run_theme_installer BLUEPRINT_FAIL_BUILD=true THEME_ACTION=install THEME_ID=custom \
  THEME_FILE="$TMP/long.blueprint" SKIP_BACKUP=true >"$TMP/out.txt" 2>&1
grep -Fq SUCCESS "$TMP/out.txt" && fail "A failed frontend build was reported as success"
cp "$TMP/manifest.json" "$PANEL/public/assets/manifest.json"

echo "Checking a Blueprint update keeps the installed themes..."
grep -Fq '|longtheme,' "$DB" || fail "Test setup: longtheme should be installed"
run_theme_installer THEME_ACTION=upgrade SKIP_BACKUP=true >"$TMP/out.txt" 2>&1 ||
  fail "Blueprint update failed: $(tail -n 5 "$TMP/out.txt")"
grep -Fq '|longtheme,' "$DB" || fail "The Blueprint update removed an installed theme"

echo "Checking an interrupted Blueprint update is completed..."
run_theme_installer BLUEPRINT_INTERRUPT_UPGRADE=true THEME_ACTION=upgrade SKIP_BACKUP=true >"$TMP/out.txt" 2>&1 ||
  fail "The interrupted Blueprint update failed: $(tail -n 5 "$TMP/out.txt")"
[ ! -e "$PANEL/storage/framework/down" ] || fail "The Blueprint update left the Panel in maintenance mode"
assert_file "$PANEL/.blueprint/extensions/blueprint/private/db/is_installed"

echo "Checking a Blueprint update stops when a theme could not be restored..."
mv "$PANEL/longtheme.blueprint" "$TMP/longtheme.saved"
: >"$BLUEPRINT_LOG"
expect_failure run_theme_installer THEME_ACTION=upgrade SKIP_BACKUP=true >"$TMP/out.txt" 2>&1
grep -Fq -- '-upgrade' "$BLUEPRINT_LOG" && fail "Blueprint was updated although a theme would be lost"
mv "$TMP/longtheme.saved" "$PANEL/longtheme.blueprint"

echo "Checking the theme menu survives a failed action..."
cp "$ROOT/lib/lib.sh" /tmp/lib.sh
theme_menu() {
  env PTERO_LOCAL_MODE=true PTERO_REPO_DIR="$ROOT" PANEL_DIR="$PANEL" bash "$ROOT/ui/themes.sh"
}
CUSTOM=$(printf '0\n' | theme_menu | sed -nE 's/^\* \[([0-9]+)\] Install a custom.*/\1/p')
# An empty path makes the custom theme action fail.
printf '%s\n\n0\n' "$CUSTOM" | theme_menu >"$TMP/out.txt" 2>&1 || fail "The theme menu exited after a failed action"
[ "$(grep -c 'Theme manager' "$TMP/out.txt")" == 2 ] || fail "The theme menu was not shown again"

# Offline stand-ins for DNS and the network, used by the tests below.
NET="$TMP/net"
mkdir -p "$NET"
cat >"$NET/getent" <<'EOF'
#!/bin/bash
case "${2:-}" in
internal.test) echo "10.0.0.5 STREAM" ;;
*) echo "140.82.121.4 STREAM" ;;
esac
EOF
cat >"$NET/curl" <<'EOF'
#!/bin/bash
# curl [options] -o FILE URL: serves $NET_ROOT/<host>/<path>; a file named
# <path>.redirect holds a Location and is answered like a real 302.
out="" write="" follow=false url=""
while [ $# -gt 0 ]; do
  case "$1" in
  -o) out="$2"; shift ;;
  -w) write="$2"; shift ;;
  --proto | --max-redirs) shift ;;
  --location) follow=true ;;
  --*) ;;
  -*L*) follow=true ;;
  -*) ;;
  *) url="$1" ;;
  esac
  shift
done
echo "$url" >>"$NET_ROOT/requests"
file="$NET_ROOT/${url#https://}"
code=200 location=""
while [ -f "$file.redirect" ]; do
  code=302 location=$(<"$file.redirect")
  [ "$follow" == true ] || break
  file="$NET_ROOT/${location#https://}" code=200 location=""
done
if [ "$code" == 302 ]; then
  [ -z "$out" ] || : >"$out"
elif [ ! -f "$file" ]; then
  exit 22
elif [ -n "$out" ]; then
  cp "$file" "$out"
else
  cat "$file"
fi
write="${write//%\{http_code\}/$code}"
write="${write//%\{redirect_url\}/$location}"
printf '%b' "$write"
EOF
chmod 755 "$NET/getent" "$NET/curl"
export NET_ROOT="$TMP/www"
mkdir -p "$NET_ROOT/github.com/o/r" "$NET_ROOT/cdn.test" "$NET_ROOT/api.github.com/repos"
with_net() { PATH="$NET:$PATH" "$@"; }

echo "Checking custom themes download through a GitHub release redirect..."
make_package "$NET_ROOT/cdn.test/file" redirected
mv "$NET_ROOT/cdn.test/file.zip" "$NET_ROOT/cdn.test/file" 2>/dev/null || true
printf 'https://cdn.test/file' >"$NET_ROOT/github.com/o/r/redirected.blueprint.redirect"
with_net run_theme_installer THEME_ACTION=install THEME_ID=custom SKIP_BACKUP=true \
  THEME_FILE=https://github.com/o/r/redirected.blueprint >"$TMP/out.txt" 2>&1 ||
  fail "A redirected download failed: $(tail -n 5 "$TMP/out.txt")"
grep -Fq '|redirected,' "$DB" || fail "The redirected theme was not installed"

echo "Checking a redirect to a private address is refused..."
mkdir -p "$NET_ROOT/internal.test"
cp "$NET_ROOT/cdn.test/file" "$NET_ROOT/internal.test/file"
printf 'https://internal.test/file' >"$NET_ROOT/github.com/o/r/evil.blueprint.redirect"
: >"$NET_ROOT/requests"
expect_failure with_net run_theme_installer THEME_ACTION=install THEME_ID=custom SKIP_BACKUP=true \
  THEME_FILE=https://github.com/o/r/evil.blueprint >"$TMP/out.txt" 2>&1
grep -Fq internal.test "$NET_ROOT/requests" && fail "The private redirect target was requested"

echo "Checking installed themes can be updated..."
release_json() { # repo asset package
  mkdir -p "$NET_ROOT/api.github.com/repos/$1/releases" "$NET_ROOT/github.com/$1"
  cp "$3" "$NET_ROOT/github.com/$1/$2"
  printf '{"tag_name":"v9","assets":[{"name":"%s","browser_download_url":"https://github.com/%s/%s","digest":"sha256:%s"}]}' \
    "$2" "$1" "$2" "$(sha256sum "$3" | awk '{print $1}')" >"$NET_ROOT/api.github.com/repos/$1/releases/latest"
}
make_package "$TMP/lumen-old.blueprint" lumen
run_theme_installer THEME_ACTION=install THEME_ID=lumen THEME_FILE="$TMP/lumen-old.blueprint" \
  SKIP_BACKUP=true >/dev/null 2>&1
printf 'new release\n' >"$TMP/package-lumen/payload.txt"
rm -f "$TMP/lumen-new.blueprint"
(cd "$TMP/package-lumen" && zip -q -r "$TMP/lumen-new.blueprint" conf.yml payload.txt)
release_json luminare-dev/lumen-pterodactyl-theme lumen.blueprint "$TMP/lumen-new.blueprint"
: >"$BLUEPRINT_LOG"
with_net env PANEL_DIR="$PANEL" SKIP_DB_BACKUP=true BACKUP_DIR="$BACKUPS" \
  bash "$ROOT/install.sh" --update-themes >"$TMP/out.txt" 2>&1 ||
  fail "--update-themes failed: $(tail -n 5 "$TMP/out.txt")"
cmp -s "$TMP/lumen-new.blueprint" "$PANEL/lumen.blueprint" || fail "The new Lumen package was not installed"
assert_contains "-install lumen" "$BLUEPRINT_LOG"
grep -Fq -- '-install longtheme' "$BLUEPRINT_LOG" && fail "A theme without an update source was reinstalled"
: >"$BLUEPRINT_LOG"
with_net env PANEL_DIR="$PANEL" SKIP_DB_BACKUP=true BACKUP_DIR="$BACKUPS" \
  bash "$ROOT/install.sh" --update-themes >"$TMP/out.txt" 2>&1
[ ! -s "$BLUEPRINT_LOG" ] || fail "An up-to-date theme was reinstalled"
assert_contains "up to date" "$TMP/out.txt"

echo "Checking the catalogue data..."
(
  # shellcheck source=/dev/null
  source "$ROOT/lib/themes.sh"
  for id in $(theme_ids); do
    [ "$(theme_get "$id" kind)" == free ] || continue
    [[ "$(theme_get "$id" sha256)" =~ ^[0-9a-f]{64}$ ]] || fail "$id has no valid SHA-256"
    [ "$(theme_get "$id" url)" == "https://github.com/$(theme_get "$id" repo)/releases/download/$(theme_get "$id" version)/$(theme_get "$id" asset)" ] ||
      fail "$id has an inconsistent URL"
  done
)
for id in abysspurple emeraldabyss crimsonabyss amberabyss neverpanel; do
  assert_contains "$id" "$TMP/catalogue.txt"
done

echo "Checking stable Panel v2 is installed from its release..."
mkdir -p "$NET_ROOT/api.github.com/repos/pterodactyl/panel"
printf '[{"tag_name":"v2.0.0","draft":false,"prerelease":false},{"tag_name":"v2.1.0-beta.1","draft":false,"prerelease":true},{"tag_name":"v1.15.3","draft":false,"prerelease":false}]' \
  >"$NET_ROOT/api.github.com/repos/pterodactyl/panel/releases?per_page=100&page=1"
panel_url() {
  with_net env PANEL_MAJOR_VERSION="$1" PTERODACTYL_PANEL_COMMIT="${2:-}" bash -c \
    'source "$1/lib/lib.sh"; get_latest_versions panel >/dev/null && echo "$PANEL_DL_URL"' _ "$ROOT"
}
[ "$(panel_url 2)" == https://github.com/pterodactyl/panel/releases/download/v2.0.0/panel.tar.gz ] ||
  fail "Panel v2 does not use the stable release: $(panel_url 2)"
[ "$(panel_url 1)" == https://github.com/pterodactyl/panel/releases/download/v1.15.3/panel.tar.gz ] ||
  fail "Panel v1 URL changed: $(panel_url 1)"
COMMIT=$(printf 'a%.0s' {1..40})
[ "$(panel_url 2 "$COMMIT")" == "https://github.com/pterodactyl/panel/archive/$COMMIT.tar.gz" ] ||
  fail "PTERODACTYL_PANEL_COMMIT is no longer honoured"

echo "Checking the telemetry opt-out reaches the Panel..."
cat >"$BIN/telemetry-php" <<'EOF'
#!/bin/bash
# Mirrors `$this->option('telemetry') ?? confirm() ? 'true' : 'false'` in Panel v1.
for arg; do
  case "$arg" in
  --telemetry= | --telemetry=0) echo false >"$TELEMETRY_RESULT" ;;
  --telemetry=*) echo true >"$TELEMETRY_RESULT" ;;
  esac
done
EOF
chmod 755 "$BIN/telemetry-php"
for wanted in true false; do
  TELEMETRY_RESULT="$TMP/telemetry" PHP_BIN="$BIN/telemetry-php" telemetry="$wanted" bash -c '
    output() { :; }; success() { :; }
    eval "$(sed -n "/^configure() {/,/^}/p" "$1/installers/panel.sh")"
    configure' _ "$ROOT"
  [ "$(<"$TMP/telemetry")" == "$wanted" ] || fail "telemetry=$wanted was stored as $(<"$TMP/telemetry")"
done

echo "Checking the Panel login works after HTTPS falls back to HTTP..."
mkdir -p "$TMP/fallback"
printf 'APP_URL="https://panel.test"\nSESSION_SECURE_COOKIE=true\n' >"$TMP/fallback/.env"
printf 'n\n' | (cd "$TMP/fallback" && FQDN=panel.test email=a@panel.test PHP_BIN=true bash -c '
  output() { :; }; warning() { :; }; success() { :; }; is_yes() { [ "$1" == y ]; }
  certbot() { return 1; }; configure_nginx() { :; }
  eval "$(sed -n "/^letsencrypt() {/,/^}/p" "$1/installers/panel.sh")"
  letsencrypt' _ "$ROOT") >/dev/null
assert_contains "APP_URL=http://panel.test" "$TMP/fallback/.env"
grep -q SESSION_SECURE_COOKIE "$TMP/fallback/.env" && fail "HTTPS-only login cookies remain on an HTTP Panel"

echo "Checking the main menu..."
timeout 20 bash "$ROOT/install.sh" </dev/null >"$TMP/menu.txt" 2>&1 && fail "The menu accepted an empty input"
[ "$(grep -c 'What would you like to do' "$TMP/menu.txt")" == 1 ] || fail "The menu loops forever without input"
CANARY=$(sed -nE 's/^\* \[[0-9]+\] Install both \[([0-9])\] and \[([0-9])\].*/\1 \2/p' "$TMP/menu.txt" | tail -n 1)
assert_contains "[${CANARY% *}] Install panel with canary" "$TMP/menu.txt"
assert_contains "[${CANARY#* }] Install Wings with canary" "$TMP/menu.txt"

echo "Checking a failed theme does not cancel a combined Wings installation..."
CHECKOUT="$TMP/checkout"
mkdir -p "$CHECKOUT"
cp -R "$ROOT/install.sh" "$ROOT/lib" "$ROOT/ui" "$ROOT/installers" "$CHECKOUT/"
echo 'exit 0' >"$CHECKOUT/ui/panel.sh"
echo "touch '$TMP/themes-ran'; exit 1" >"$CHECKOUT/ui/themes.sh"
echo "touch '$TMP/wings-ran'" >"$CHECKOUT/ui/wings.sh"
printf '2\ny\ny\n' | PANEL_DIR="$PANEL" bash "$CHECKOUT/install.sh" >"$TMP/out.txt" 2>&1 || true
[ -e "$TMP/themes-ran" ] || fail "Test setup: the theme step did not run"
[ -e "$TMP/wings-ran" ] || fail "Wings was skipped because a theme failed"

echo "Checking Panel v2 is not offered v1 themes..."
rm -f "$TMP/themes-ran"
sed -i "s/'version' => '[^']*'/'version' => '2.0.0'/" "$PANEL/config/app.php"
printf '0\ny\n' | PANEL_DIR="$PANEL" bash "$CHECKOUT/install.sh" >"$TMP/out.txt" 2>&1
[ ! -e "$TMP/themes-ran" ] || fail "Blueprint themes were offered on Panel v2"
sed -i "s/'version' => '[^']*'/'version' => '1.15.1'/" "$PANEL/config/app.php"

echo "Checking Nookure is available as a theme..."
assert_contains "* nookure " "$TMP/catalogue.txt"
nookure_env() {
  env PANEL_DIR="$PANEL" BACKUP_DIR="$BACKUPS" SKIP_DB_BACKUP=true NOOKURE_PACKAGE_FILE="$TMP/long.tar.gz" \
    NOOKURE_PHP_BIN="$BIN/nookure-php" NOOKURE_COMPOSER_BIN="$BIN/composer" "$@"
}
: >"$NOOKURE_LOG"
nookure_env bash "$ROOT/install.sh" --theme nookure >"$TMP/out.txt" 2>&1 ||
  fail "--theme nookure failed: $(tail -n 5 "$TMP/out.txt")"
assert_contains "composer install" "$NOOKURE_LOG"
expect_failure nookure_env bash "$ROOT/install.sh" --theme nookure --no-backup >"$TMP/out.txt" 2>&1

: >"$NOOKURE_LOG"
printf '0\n' | nookure_env bash "$ROOT/install.sh" --theme >"$TMP/out.txt" 2>&1
CHOICE=$(sed -nE 's/^\* \[([0-9]+)\] Install Nookure.*/\1/p' "$TMP/out.txt")
[ -n "$CHOICE" ] || fail "The theme menu does not list Nookure"
printf '%s\n\ny\n0\n' "$CHOICE" | nookure_env bash "$ROOT/install.sh" --theme >"$TMP/out.txt" 2>&1 ||
  fail "Nookure failed from the theme menu: $(tail -n 5 "$TMP/out.txt")"
assert_contains "composer install" "$NOOKURE_LOG"

echo "Checking the repository rename helper..."
mkdir -p "$CHECKOUT/scripts"
cp "$ROOT/scripts/set-github-repo.sh" "$CHECKOUT/scripts/"
for name in someone/fork-one someone/fork-two; do
  bash "$CHECKOUT/scripts/set-github-repo.sh" "$name" >/dev/null
  assert_contains "GITHUB_REPO:-$name}" "$CHECKOUT/install.sh"
done

echo "Checking Pterodactyl v2 is rejected for Blueprint themes..."
sed -i "s/1.15.1/2.0.0/" "$PANEL/config/app.php"
expect_failure run_nookure_installer NOOKURE_PACKAGE_FILE="$NOOKURE_PACKAGE" \
  NOOKURE_SHA256="$NOOKURE_DIGEST"
expect_failure run_theme_installer THEME_ACTION=install THEME_ID=custom \
  THEME_FILE="$PACKAGE" SKIP_BACKUP=true

echo "All installer+ tests passed."
