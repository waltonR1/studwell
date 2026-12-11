#!/usr/bin/env bash
# Render deployment templates on Linux after cloning the source repository.
set -Eeuo pipefail
umask 077
[[ $# == 2 ]] || { echo 'Usage: bash ops/render-site.sh SITE OUTPUT_DIR' >&2; exit 2; }
site=$1
[[ "$site" =~ ^[a-z][a-z0-9]{0,15}$ ]] || { echo 'Invalid site identifier' >&2; exit 2; }
app_port=${APP_PORT:-3000}
preview_port=${PREVIEW_PORT:-80}
backup_time=${BACKUP_TIME:-03:00:00}
[[ "$app_port" =~ ^[1-9][0-9]{0,4}$ && "$app_port" -ge 1024 && "$app_port" -le 65535 && "$app_port" != 3306 ]] || { echo 'Invalid APP_PORT' >&2; exit 2; }
[[ "$preview_port" =~ ^[1-9][0-9]{0,4}$ && "$preview_port" -le 65535 && ( "$preview_port" == 80 || "$preview_port" -ge 1024 ) && "$preview_port" != 3306 && "$preview_port" != "$app_port" ]] || { echo 'Invalid PREVIEW_PORT' >&2; exit 2; }
[[ "$backup_time" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$ ]] || { echo 'Invalid BACKUP_TIME' >&2; exit 2; }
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
sed -i "s/^NITRO_PORT=3000$/NITRO_PORT=$app_port/" "$out/templates/runtime.env.example"
sed -i "s/^APP_PORT=3000$/APP_PORT=$app_port/" "$out/templates/maintenance.env.example"
for template in nginx-site.template nginx-site-production.template; do
  sed -i "s|127.0.0.1:3000|127.0.0.1:$app_port|g" "$out/templates/$template"
done
sed -i "s/listen @LISTEN@80 default_server;/listen @LISTEN@$preview_port default_server;/" "$out/templates/nginx-site.template"
sed -i "s/03:00:00 Asia\/Shanghai/$backup_time Asia\/Shanghai/" "$out/systemd/$site-backup.timer"
for file in "$out"/scripts/*.sh "$out"/tests/*.sh "$out/templates/certbot-deploy-hook.sh"; do
  bash -n "$file"
done
bash -n "$out/templates/$site-preview-ip-dispatcher"
echo "Deployment files generated: $out"
