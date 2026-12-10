#!/usr/bin/env bash
set -Eeuo pipefail
source /srv/studwell/scripts/common.sh
source "$BASE/scripts/switch-checked.sh"
recover=0
if [[ ${1:-} == --recover ]]; then recover=1; shift; fi
if [[ $# == 0 || ${1:-} == --list ]]; then
  for d in "$BASE/releases/"*; do
    [[ -f "$d/.release-verified" ]] || continue
    printf '%s' "$(basename "$d")"; [[ "$d" != "$(readlink -f "$BASE/current")" ]] || printf ' [CURRENT]'; printf '\n'
  done
  exit 0
fi
[[ $# == 1 && "$1" =~ ^[0-9]{8}-[0-9]{6}-[0-9a-f]{7,40}$ ]]
unset STUDWELL_DEPLOY_LOCK_HELD
lock
log_to rollback
OLD=$(active_release)
NEW="$BASE/releases/$1"
[[ -d "$NEW" && ! -L "$NEW" && -f "$NEW/.release-verified" && -s "$NEW/.output/server/index.mjs" && -s "$NEW/.output/server/task-worker.mjs" && -d "$NEW/node_modules" ]]
[[ "$NEW" != "$OLD" ]] || exit 0
if ((recover)); then
  state=$(systemctl show "$SERVICE" -p ActiveState --value)
  [[ "$state" == inactive || "$state" == failed ]] || { echo 'Recovery requires inactive/failed service.'; exit 1; }
else
  assert_running "$OLD"
fi
diff -qr "$OLD/drizzle" "$NEW/drizzle"
check_db "$NEW"
read -rp "Type $1 to confirm: " answer
[[ "$answer" == "$1" ]] || exit 1
RECOVERY_REQUIRED=0
trap recover_switch EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
switch_checked "$OLD" "$NEW"
echo '[SUCCESS] Rollback completed.'
