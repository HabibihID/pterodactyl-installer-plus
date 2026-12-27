#!/bin/bash

set -e -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY="${1:-}"

if [[ ! "$REPOSITORY" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  echo "Usage: $0 <github-owner/repository>" >&2
  echo "Example: $0 username/pterodactyl-installer-plus" >&2
  exit 2
fi

# The current name comes from install.sh, so the script can be run repeatedly.
OLD_REPOSITORY=$(sed -nE 's/^export GITHUB_REPO="\$\{GITHUB_REPO:-([^}]+)\}"$/\1/p' "$ROOT/install.sh")
[ -n "$OLD_REPOSITORY" ] || {
  echo "Could not read the current repository from install.sh." >&2
  exit 1
}
SELF="$ROOT/scripts/set-github-repo.sh"
changed=0

while IFS= read -r -d '' file; do
  [ "$file" == "$SELF" ] && continue
  if grep -Fq "$OLD_REPOSITORY" "$file"; then
    sed -i "s|$OLD_REPOSITORY|$REPOSITORY|g" "$file"
    changed=$((changed + 1))
  fi
done < <(find "$ROOT" -path "$ROOT/.git" -prune -o -type f -print0)

echo "Updated $changed file(s) to use https://github.com/$REPOSITORY."
echo "Review the diff, then commit the repository before publishing it."
