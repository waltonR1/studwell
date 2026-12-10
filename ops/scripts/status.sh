#!/usr/bin/env bash
set -Eeuo pipefail
source /srv/studwell/scripts/common.sh
rc=0
hostname; date -Is; node -v; npm -v; free -h; df -h /srv/studwell
for unit in mysql.service nginx.service studwell.service chrony.service ufw.service studwell-backup.timer; do
  echo "=== $unit ==="; systemctl is-active "$unit" || rc=1; systemctl is-enabled "$unit" || rc=1
done
r=$(active_release) || exit 1
cat "$r/.release-info"
assert_running "$r" || rc=1
check_db "$r" || rc=1
systemctl list-timers --all studwell-backup.timer --no-pager
ls -ld "$BASE/releases/"* "$BASE/backups/"* 2>/dev/null || true
if (flock -ns 8) 8>>"$BASE/.maintenance.lock"; then echo 'Maintenance lock available'; else echo 'Maintenance busy'; fi
exit "$rc"
