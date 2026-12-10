#!/usr/bin/env bash
set -Eeuo pipefail
source /srv/studwell/scripts/common.sh
source "$BASE/scripts/build-release.sh"
unset STUDWELL_DEPLOY_LOCK_HELD
lock
if [[ ${1:-} == --resume-start ]]; then
  [[ $# == 1 ]]
  NEW=$(active_release)
  check_db "$NEW"
  sudo systemctl enable "$SERVICE"
  sudo systemctl restart "$SERVICE"
  assert_running "$NEW"
  touch "$NEW/.release-verified"
  echo "[SUCCESS] Resumed initial start: $NEW"
  exit 0
fi
[[ $# == 0 ]]
[[ ! -e "$BASE/current" && ! -L "$BASE/current" ]]
commit=$(fetch_commit)
NEW="$BASE/releases/$(date +%Y%m%d-%H%M%S)-${commit:0:7}"
build_release "$commit" "$NEW"
(
 cd "$NEW"; load_env
 npm run db:init -- --dry-run
 npm run db:init
 npm run db:site -- --dry-run
 npm run db:site
 npm run db:check
 npm run search:index
)
check_db "$NEW"
switch_release "$NEW"
sudo systemctl enable --now "$SERVICE"
assert_running "$NEW"
touch "$NEW/.release-verified"
echo "[SUCCESS] Initial release: $NEW"
