#!/usr/bin/env bash
set -Eeuo pipefail
source /srv/studwell/scripts/common.sh
lock
log_to backup
stamp=$(date +%Y%m%d-%H%M%S)
target="$BASE/backups/studwell-$stamp"
tmp="$BASE/backups/.studwell-$stamp.tmp"
restart=0
cleanup() {
  local rc=$?
  trap - EXIT
  if ((restart)); then
    sudo -n /usr/bin/systemctl start studwell.service && health || rc=1
  fi
  if ((rc)) && [[ -d "$tmp" ]]; then rm -rf -- "$tmp"; fi
  exit "$rc"
}
[[ ! -e "$target" ]]
mkdir "$tmp"
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
r=$(active_release)
state=$(systemctl show "$SERVICE" -p ActiveState --value)
if [[ ${STUDWELL_DEPLOY_LOCK_HELD:-0} == 1 ]]; then
  [[ "$state" == inactive ]]
else
  [[ "$state" == active ]]
  assert_running "$r"
  restart=1
  sudo -n /usr/bin/systemctl stop studwell.service
fi
mysqldump --defaults-file="$BASE/config/backup.cnf" --single-transaction --quick --skip-lock-tables --no-tablespaces --set-gtid-purged=OFF --column-statistics=0 --hex-blob --triggers "$DATABASE" | gzip -6 > "$tmp/database.sql.gz"
tar -czf "$tmp/persistent.tar.gz" -C "$BASE" media .data search config
{ echo "backup_time=$(date -Is)"; echo "hostname=$(hostname)"; echo "database=$DATABASE"; echo "release_path=$r"; cat "$r/.release-info"; echo "mysql_version=$(mysql --version)"; } > "$tmp/metadata.txt"
if ((restart)); then sudo -n /usr/bin/systemctl start studwell.service; restart=0; fi
gzip -t "$tmp/database.sql.gz"
tar -tzf "$tmp/persistent.tar.gz" >/dev/null
(cd "$tmp"; sha256sum database.sql.gz persistent.tar.gz metadata.txt > SHA256SUMS; sha256sum -c SHA256SUMS)
mv -T -- "$tmp" "$target"
if [[ ${STUDWELL_DEPLOY_LOCK_HELD:-0} != 1 ]]; then health; fi
echo "[SUCCESS] Backup completed: $target"
