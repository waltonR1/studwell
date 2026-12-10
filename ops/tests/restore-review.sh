#!/usr/bin/env bash
# Staging-only recovery exercise. Starts a separate MySQL + app, never writes source DB.
# Usage: bash restore-review.sh BACKUP_DIR RELEASE_DIR [LOCAL_PATCH_ROOT]
set -Eeuo pipefail
umask 077
[[ $# -ge 2 && $# -le 3 ]]
B=$(readlink -f "$1"); SOURCE=$(readlink -f "$2"); PATCH=${3:-}
[[ -f "$B/SHA256SUMS" && -s "$SOURCE/.output/server/index.mjs" ]]
for port in 3307 3011; do
  ! ss -H -lnt "sport = :$port" | grep -q . || { echo "Port $port occupied"; exit 1; }
done
R=$(mktemp -d /tmp/studwell-restore-review.XXXXXXXX)
echo "Recovery artifacts (sensitive, mode 700): $R"
DB=/opt/mysql/current/bin
export LD_LIBRARY_PATH=/opt/mysql/compat
app_pid=''
mysql_started=0
cleanup() {
  local rc=$?
  trap - EXIT
  if [[ -n "$app_pid" ]]; then
    kill -TERM -- "-$app_pid" 2>/dev/null || true
    wait "$app_pid" 2>/dev/null || true
  fi
  if ((mysql_started)); then
    "$DB/mysqladmin" --defaults-file="$R/root.cnf" shutdown || rc=1
  fi
  echo "Recovery exercise exit=$rc; isolated artifacts retained: $R"
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
(cd "$B"; sha256sum -c SHA256SUMS)
gzip -t "$B/database.sql.gz"
if zcat "$B/database.sql.gz" | grep -iE '^[[:space:]]*(USE|CREATE DATABASE|DROP DATABASE)[[:space:]]|DEFINER[[:space:]]*='; then
  echo 'Cross-database/DEFINER SQL requires manual review'; exit 1
fi
if tar -tzf "$B/persistent.tar.gz" | grep -E '(^/|(^|/)\.\.(/|$))'; then exit 1; fi
mkdir "$R/persistent" "$R/mysql"
tar --same-permissions -xzf "$B/persistent.tar.gz" -C "$R/persistent"
tar -dzf "$B/persistent.tar.gz" -C "$R/persistent"
[[ $(find "$R/persistent/.data" -type f | wc -l) == 0 ]] || { echo 'Pending media coordination requires path-specific manual review'; exit 1; }
ROOT_PASS=$(openssl rand -hex 24)
APP_PASS=$(openssl rand -hex 24)
printf '[client]\nuser=root\npassword=%s\nsocket=%s/mysql.sock\nprotocol=SOCKET\n' "$ROOT_PASS" "$R" > "$R/root.cnf"
cat > "$R/bootstrap.sql" <<SQL
ALTER USER 'root'@'localhost' IDENTIFIED BY '$ROOT_PASS';
CREATE DATABASE studwell_restore_review CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
CREATE USER 'restore_app'@'127.0.0.1' IDENTIFIED BY '$APP_PASS';
GRANT SELECT,INSERT,UPDATE,DELETE ON studwell_restore_review.* TO 'restore_app'@'127.0.0.1';
SQL
"$DB/mysqld" --no-defaults --initialize-insecure --basedir=/opt/mysql/current --datadir="$R/mysql" --log-error="$R/init.log"
"$DB/mysqld" --no-defaults --basedir=/opt/mysql/current --datadir="$R/mysql" --socket="$R/mysql.sock" --pid-file="$R/mysql.pid" --port=3307 --bind-address=127.0.0.1 --mysqlx=OFF --skip-name-resolve --init-file="$R/bootstrap.sql" --log-error="$R/mysql.log" --daemonize
mysql_started=1
zcat "$B/database.sql.gz" | "$DB/mysql" --defaults-file="$R/root.cnf" studwell_restore_review
"$DB/mysql" --defaults-file="$R/root.cnf" -N -e "SELECT COUNT(*) AS restored_tables FROM information_schema.tables WHERE table_schema='studwell_restore_review';"
cp -a --reflink=auto "$SOURCE" "$R/app"
if [[ -n "$PATCH" ]]; then
  cp "$PATCH/scripts/database.mjs" "$R/app/scripts/database.mjs"
  cp "$PATCH/scripts/lib/database.mjs" "$R/app/scripts/lib/database.mjs"
fi
export NODE_ENV=production NITRO_HOST=127.0.0.1 NITRO_PORT=3011
export NUXT_DATABASE_URL="mysql://restore_app:$APP_PASS@127.0.0.1:3307/studwell_restore_review"
export DATABASE_MIGRATION_URL=''
export NUXT_MEDIA_STORAGE_PATH="$R/persistent/media"
export NUXT_SEARCH_STORAGE_PATH="$R/persistent/search"
export NUXT_ADMIN_ORIGIN=http://127.0.0.1:3011 NUXT_ADMIN_COOKIE_SECURE=false NUXT_ADMIN_TRUSTED_PROXY_IPS='' NUXT_INQUIRY_SMTP_URL=''
cd "$R/app"
node scripts/database.mjs check --require-ready
# Disable cleanup jobs in the RESTORED database only; exercise one real search Worker.
"$DB/mysql" --defaults-file="$R/root.cnf" studwell_restore_review -e "UPDATE admin_tasks SET enabled=0; UPDATE admin_tasks SET enabled=1,active_run_id=NULL,active_token=NULL,owner_id=NULL,lease_until=NULL,next_run_at=UTC_TIMESTAMP(3) WHERE code='search_rebuild';"
baseline=$("$DB/mysql" --defaults-file="$R/root.cnf" -N studwell_restore_review -e 'SELECT COALESCE(MAX(id),0) FROM admin_task_runs;')
setsid node .output/server/index.mjs > "$R/app.log" 2>&1 &
app_pid=$!
for ((i=0;i<30;i++)); do
  if curl --noproxy '*' -fsS -o /dev/null http://127.0.0.1:3011/en 2>/dev/null; then break; fi
  kill -0 "$app_pid"; sleep 1
done
for url in /en /zh /admin /search/manifest.json; do
  curl --noproxy '*' -fsS -o /dev/null "http://127.0.0.1:3011$url"
  echo "[PASS] Restored HTTP $url"
done
image=$(find "$R/persistent/media/uploads" -type f \( -name '*.jpg' -o -name '*.png' -o -name '*.webp' \) -print -quit)
[[ -n "$image" ]]
key=${image#"$R/persistent/media/"}
for url in "/$key" "/_ipx/w_64/$key"; do
  curl --noproxy '*' -fsS -o /dev/null "http://127.0.0.1:3011$url"
  echo '[PASS] Restored media/resize'
done
worker_ok=0
for ((i=0;i<45;i++)); do
  successes=$("$DB/mysql" --defaults-file="$R/root.cnf" -N studwell_restore_review -e "SELECT COUNT(*) FROM admin_task_runs r JOIN admin_tasks t ON t.id=r.task_id WHERE t.code='search_rebuild' AND r.id>$baseline AND r.status='success';")
  if ((successes>0)); then worker_ok=1; break; fi
  sleep 1
done
((worker_ok)) || { echo 'Restored Worker did not finish successfully'; exit 1; }
echo '[PASS] Restored real task Worker rebuilt search'
node scripts/database.mjs check --require-ready
echo '[SUCCESS] Restored DB, files, HTTP, media and task checks passed. Login/permissions/write business flows not covered.'
