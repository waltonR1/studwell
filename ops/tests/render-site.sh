#!/usr/bin/env bash
# Isolated rendering checks; never touches services, databases or /srv.
set -Eeuo pipefail
OPS=$(cd -- "$(dirname -- "$0")/.." && pwd)
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
bash "$OPS/render-site.sh" alpha "$root/alpha"
grep -Fxq 'APP_PORT=3000' "$root/alpha/templates/maintenance.env.example"
grep -Fq 'listen @LISTEN@80 default_server;' "$root/alpha/templates/nginx-site.template"
APP_PORT=3002 PREVIEW_PORT=8082 BACKUP_TIME=03:30:00 bash "$OPS/render-site.sh" beta "$root/beta"
grep -Fxq 'APP_PORT=3002' "$root/beta/templates/maintenance.env.example"
grep -Fxq 'NITRO_PORT=3002' "$root/beta/templates/runtime.env.example"
grep -Fq '127.0.0.1:3002' "$root/beta/templates/nginx-site.template"
grep -Fq '127.0.0.1:3002' "$root/beta/templates/nginx-site-production.template"
grep -Fq 'listen @LISTEN@8082 default_server;' "$root/beta/templates/nginx-site.template"
grep -Fq 'listen @LISTEN@80;' "$root/beta/templates/nginx-site.template"
grep -Fq 'OnCalendar=*-*-* 03:30:00 Asia/Shanghai' "$root/beta/systemd/beta-backup.timer"
if grep -Fq 8082 "$root/beta/templates/nginx-site-production.template"; then exit 1; fi
mkdir -p "$root/config"
printf 'DATABASE=fixture\nAPP_PORT=3002\n' > "$root/config/maintenance.env"
sed "s|/srv/studwell|$root|g" "$OPS/scripts/common.sh" > "$root/common.sh"
[[ $(bash -c 'source "$1/common.sh"; printf "%s" "$HEALTH_URL"' _ "$root") == http://127.0.0.1:3002/en ]]
for assignment in APP_PORT=3306 APP_PORT=03002 APP_PORT=65536 PREVIEW_PORT=443 BACKUP_TIME=25:00:00; do
  if env "$assignment" bash "$OPS/render-site.sh" invalid "$root/rejected"; then exit 1; fi
  [[ ! -e "$root/rejected" ]]
done
if APP_PORT=8082 PREVIEW_PORT=8082 bash "$OPS/render-site.sh" invalid "$root/rejected"; then exit 1; fi
echo '[PASS] Default rendering, multiple-site ports, shared HTTP/HTTPS, backup time, health URL and invalid inputs'
