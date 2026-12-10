#!/usr/bin/env bash
set -Eeuo pipefail
source /srv/studwell/scripts/common.sh
source "$BASE/scripts/build-release.sh"
source "$BASE/scripts/switch-checked.sh"
force=0; requested=''
while (($#)); do
  case "$1" in
    --force) force=1; shift ;;
    --commit) [[ $# -ge 2 && -z "$requested" ]]; requested=$2; shift 2 ;;
    *) echo 'Usage: deploy.sh [--force] [--commit FULL_SHA]'; exit 2 ;;
  esac
done
unset STUDWELL_DEPLOY_LOCK_HELD
lock
log_to deploy
OLD=$(active_release)
assert_running "$OLD"
RECOVERY_REQUIRED=0
trap recover_switch EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
commit=$(resolve_commit "$requested")
if grep -Fxq "git_commit=$commit" "$OLD/.release-info" && ((force == 0)); then echo 'Already current'; exit 0; fi
NEW="$BASE/releases/$(date +%Y%m%d-%H%M%S)-${commit:0:7}"
build_release "$commit" "$NEW"
diff -qr "$OLD/drizzle" "$NEW/drizzle"
check_db "$NEW"
switch_checked "$OLD" "$NEW"
echo '[SUCCESS] Deployment completed.'
