#!/usr/bin/env bash
# Render deployment templates on Linux after cloning the source repository.
set -Eeuo pipefail
umask 077
[[ $# == 2 ]] || { echo 'Usage: bash ops/render-site.sh SITE OUTPUT_DIR' >&2; exit 2; }
site=$1
[[ "$site" =~ ^[a-z][a-z0-9]{0,15}$ ]] || { echo 'Invalid site identifier' >&2; exit 2; }
source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
out=$2
[[ ! -e "$out" && ! -L "$out" ]] || { echo 'Output already exists; refusing to overwrite' >&2; exit 1; }
out=$(realpath -m -- "$out")
[[ "$out" != "$source_dir" && "$out" != "$source_dir/"* ]] || { echo 'Output must be outside the source ops directory' >&2; exit 1; }
mkdir -p -- "$(dirname -- "$out")"
mkdir -m 0700 -- "$out"
out=$(cd -- "$out" && pwd)
for part in scripts systemd templates tests; do
  cp -R -- "$source_dir/$part" "$out/$part"
done
upper=$(printf '%s' "$site" | tr '[:lower:]' '[:upper:]')
while IFS= read -r -d '' file; do
  sed -i -e "s/studwell/$site/g" -e "s/STUDWELL/$upper/g" "$file"
  name=${file##*/}
  renamed=${name//studwell/$site}
  if [[ "$name" != "$renamed" ]]; then mv -- "$file" "${file%/*}/$renamed"; fi
done < <(find "$out" -type f -print0)
for file in "$out"/scripts/*.sh "$out"/tests/*.sh "$out/templates/certbot-deploy-hook.sh"; do
  bash -n "$file"
done
echo "Deployment files generated: $out"
