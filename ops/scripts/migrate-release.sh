#!/usr/bin/env bash
# Interactive maintenance only; never automatically roll code back after DDL.
set -Eeuo pipefail
source /srv/studwell/scripts/common.sh
source "$BASE/scripts/build-release.sh"
[[ $# == 2 && "$1" == --commit && "$2" =~ ^[0-9a-f]{40}$ ]]
[[ -t 0 && -t 1 ]] || { echo 'An interactive terminal is required.'; exit 1; }
unset STUDWELL_DEPLOY_LOCK_HELD
lock
OLD=$(active_release)
assert_running "$OLD"
commit=$(resolve_commit "$2")
NEW="$BASE/releases/$(date +%Y%m%d-%H%M%S)-${commit:0:7}"
build_release "$commit" "$NEW"
(
  cd "$NEW"; load_env
  npm run db:migrate -- --dry-run
)
printf 'Old: %s\nNew: %s\n' "$OLD" "$NEW"
read -rp 'Type MIGRATE after reviewing SQL, compatibility, backup and recovery plan: ' answer
[[ "$answer" == MIGRATE ]]
sudo -v
phase=before-stop
finish() {
  local rc=$?
  trap - EXIT
  if ((rc)) && [[ "$phase" == stopped ]]; then
    sudo systemctl start "$SERVICE" && assert_running "$OLD" || echo '[ERROR] Restore old service manually.'
  elif ((rc)) && [[ "$phase" == migration || "$phase" == start ]]; then
    sudo systemctl stop "$SERVICE" || true
    echo "[ERROR] Database may have changed. Service left stopped. Preserve backup; investigate $NEW. Do not automatically start old code."
  fi
  exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
phase=stopped
sudo systemctl stop "$SERVICE"
STUDWELL_DEPLOY_LOCK_HELD=1 "$BASE/scripts/backup.sh"
phase=migration
(
  cd "$NEW"; load_env
  npm run db:migrate
  npm run db:sync:rbac
)
check_db "$NEW"
switch_release "$NEW"
phase=start
sudo systemctl reset-failed "$SERVICE"
sudo systemctl start "$SERVICE"
assert_running "$NEW"
check_db "$NEW"
touch "$NEW/.release-verified"
phase=done
echo "[SUCCESS] Migrated release: $NEW; perform HTTPS and business acceptance now."
