#!/usr/bin/env bash
set -euo pipefail
sha=${1:?commit SHA}
[[ $sha =~ ^[0-9a-f]{40}$ ]]
base=/var/www/osc45
release=$(mktemp -d "$base/releases/${sha:0:12}.XXXXXX")
chmod 755 "$release"
trap 'rm -rf -- "$release"' EXIT
tar -xzf - -C "$release"
[[ -f "$release/public/index.php" && -f "$release/public/admin.php" && -f "$release/app/defaults.json" ]]
while IFS= read -r -d '' f; do php -l "$f"; done < <(find "$release" -type f -name '*.php' -print0)
php -r 'json_decode(file_get_contents($argv[1]),true,512,JSON_THROW_ON_ERROR);' "$release/app/defaults.json"
# Atomic switch. Persistent content is outside this directory.
ln -s "$release" "$base/.current-$$"
mv -Tf "$base/.current-$$" "$base/current"
trap - EXIT
printf 'Published %s\n' "$release"
# Retain last five releases, including current, for manual rollback.
current=$(readlink -f "$base/current")
find "$base/releases" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p\n' | sort -nr | tail -n +6 | cut -d' ' -f2- | while IFS= read -r old; do [[ "$old" == "$current" ]] || rm -rf -- "$old"; done
