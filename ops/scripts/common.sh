#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
BASE=/srv/studwell
SERVICE=studwell.service
export PATH=/usr/local/bin:/usr/bin:/bin
source "$BASE/config/maintenance.env"
APP_USER=${APP_USER:-$(id -un)}
[[ "$APP_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]
[[ "$DATABASE" =~ ^[a-zA-Z0-9_]+$ ]]
HEALTH_PATH=${HEALTH_PATH:-/en}
[[ "$HEALTH_PATH" == /* && "$HEALTH_PATH" != //* && "$HEALTH_PATH" != *$'\n'* ]]
APP_PORT=${APP_PORT:-3000}
[[ "$APP_PORT" =~ ^[1-9][0-9]{0,4}$ && "$APP_PORT" -ge 1024 && "$APP_PORT" -le 65535 && "$APP_PORT" != 3306 ]]
HEALTH_URL="http://127.0.0.1:$APP_PORT$HEALTH_PATH"
lock() {
  if [[ ${STUDWELL_DEPLOY_LOCK_HELD:-0} == 1 ]]; then
    [[ /proc/$$/fd/8 -ef "$BASE/.maintenance.lock" ]] || { echo 'Invalid inherited lock'; exit 1; }
  else
    exec 8>>"$BASE/.maintenance.lock"
  fi
  flock -nx 8 || { echo 'Maintenance busy'; exit 1; }
}
health() {
  local code state
  for ((i=0;i<30;i++)); do
    state=$(systemctl show "$SERVICE" -p ActiveState --value) || return 1
    [[ "$state" != failed ]] || return 1
    code=$(curl --noproxy '*' -s --max-time 3 -o /dev/null -w '%{http_code}' "$HEALTH_URL") || code=000
    if [[ "$code" == 200 ]] && systemctl is-active --quiet "$SERVICE"; then return 0; fi
    sleep 2
  done
  return 1
}
active_release() {
  [[ -L "$BASE/current" ]] || return 1
  local r
  r=$(readlink -f "$BASE/current") || return 1
  [[ "$r" == "$BASE/releases/"* && -f "$r/.release-info" ]] || return 1
  printf '%s\n' "$r"
}
assert_running() {
  local pid cwd
  systemctl is-active --quiet "$SERVICE" || return 1
  # Type=simple can report active before the child has applied User/WorkingDirectory.
  # Wait for HTTP readiness before reading /proc; otherwise a healthy start can race.
  health || return 1
  pid=$(systemctl show "$SERVICE" -p MainPID --value) || return 1
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
  if [[ "$APP_USER" == "$(id -un)" ]]; then
    cwd=$(readlink -f "/proc/$pid/cwd") || return 1
  else
    cwd=$(sudo -n -u "$APP_USER" /usr/local/libexec/studwell/runtime-cwd.sh) || return 1
  fi
  [[ "$cwd" == "$1" ]] || return 1
}
load_env() {
  set -a
  source "$BASE/config/runtime.env"
  source "$BASE/config/migration.env"
  set +a
}
check_db() (
  cd "$1"
  load_env
  npm run runtime:check || exit 1
  if node -e 'process.exit(JSON.parse(require("node:fs").readFileSync("package.json", "utf8")).scripts["db:check:ready"] ? 0 : 1)'; then
    npm run db:check:ready
  else
    # Compatibility with existing releases. New releases use an exit-code contract.
    output=$(npm run db:migrate -- --dry-run) || exit 1
    printf '%s\n' "$output"
    grep -Fxq '[DB] 待执行迁移 []' <<<"$output" || exit 1
    npm run db:check
  fi
)
switch_release() {
  local link="$BASE/.current-$$"
  ln -s -- "$1" "$link" || return 1
  mv -Tf -- "$link" "$BASE/current" || { rm -f -- "$link"; return 1; }
}
log_to() { exec > >(tee -a "$BASE/logs/$1-$(date +%Y%m%d-%H%M%S).log") 2>&1; }
