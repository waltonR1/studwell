#!/usr/bin/env bash
# Internal helper: called with lock held, compatible database verified.
switch_checked() {
  local old="$1" new="$2"
  sudo -v
  RECOVERY_REQUIRED=1
  sudo systemctl stop "$SERVICE"
  STUDWELL_DEPLOY_LOCK_HELD=1 "$BASE/scripts/backup.sh"
  switch_release "$new"
  sudo systemctl reset-failed "$SERVICE"
  sudo systemctl start "$SERVICE"
  assert_running "$new"
  check_db "$new"
  touch "$new/.release-verified"
  RECOVERY_REQUIRED=0
}
recover_switch() {
  local rc=$?
  trap - EXIT
  if ((rc && RECOVERY_REQUIRED)); then
    echo '[ERROR] Switching back to previous code (not data).'
    if sudo systemctl stop "$SERVICE" && switch_release "$OLD" && sudo systemctl reset-failed "$SERVICE" && sudo systemctl start "$SERVICE" && assert_running "$OLD"; then
      echo '[INFO] Previous release recovered.'
    else
      echo '[ERROR] Manual recovery required.'
    fi
  fi
  exit "$rc"
}
