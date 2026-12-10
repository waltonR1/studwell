#!/usr/bin/env bash
set -Eeuo pipefail
source /srv/studwell/scripts/common.sh
[[ $# -le 1 && ( ${1:-} == '' || ${1:-} == --dry-run || ${1:-} == --apply ) ]]
unset STUDWELL_DEPLOY_LOCK_HELD
lock
[[ ${1:-} != --apply ]] || log_to cleanup
r=$(active_release)
assert_running "$r"
export LC_ALL=C
D=(); F=()
# Snapshot lists with checked command exit codes (no process-substitution masking).
list=$(find "$BASE/releases" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort -r)
rank=0
while IFS= read -r n; do
  [[ "$n" =~ ^[0-9]{8}-[0-9]{6}-[0-9a-f]{7,40}$ ]] || continue
  d="$BASE/releases/$n"
  [[ -f "$d/.release-verified" && -f "$d/.release-info" && -s "$d/.output/server/index.mjs" && -s "$d/.output/server/task-worker.mjs" && -d "$d/node_modules" ]] || continue
  if grep -Fxq 'test_release=true' "$d/.release-info"; then continue; fi
  rank=$((rank+1))
  if ((rank>3)) && [[ "$d" != "$r" ]]; then D+=("$d"); else echo "[KEEP] $d"; fi
done <<<"$list"
list=$(find "$BASE/backups" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort -r)
rank=0; cutoff=$(date -d '7 days ago' +%s)
while IFS= read -r n; do
  [[ "$n" =~ ^studwell-[0-9]{8}-[0-9]{6}$ ]] || continue
  d="$BASE/backups/$n"
  [[ -s "$d/database.sql.gz" && -s "$d/persistent.tar.gz" && -s "$d/metadata.txt" && -s "$d/SHA256SUMS" ]] || continue
  (cd "$d"; diff -u SHA256SUMS <(sha256sum database.sql.gz persistent.tar.gz metadata.txt)) || { echo "Invalid backup: $d"; exit 1; }
  rank=$((rank+1)); modified=$(stat -c %Y "$d")
  if ((rank>3 && modified<cutoff)); then D+=("$d"); else echo "[KEEP] $d"; fi
done <<<"$list"
cutoff=$(date -d '30 days ago' +%s)
list=$(find "$BASE/logs" -mindepth 1 -maxdepth 1 -type f -printf '%f\n')
while IFS= read -r n; do
  [[ "$n" =~ ^(backup|deploy|rollback|cleanup)-[0-9]{8}-[0-9]{6}\.log$ ]] || continue
  f="$BASE/logs/$n"; modified=$(stat -c %Y "$f")
  if ((modified<cutoff)); then F+=("$f"); fi
done <<<"$list"
for d in "${D[@]}"; do echo "[PLAN REMOVE] $d"; done
for f in "${F[@]}"; do echo "[PLAN REMOVE] $f"; done
if [[ ${1:-} == --apply ]]; then
  assert_running "$r"
  for d in "${D[@]}"; do [[ -d "$d" && ! -L "$d" && "$d" != "$r" ]]; done
  for f in "${F[@]}"; do [[ -f "$f" && ! -L "$f" ]]; done
  for d in "${D[@]}"; do rm -rf -- "$d"; done
  for f in "${F[@]}"; do rm -f -- "$f"; done
  echo "[SUCCESS] Removed items: $((${#D[@]}+${#F[@]}))"
else echo "[SUCCESS] Removable items: $((${#D[@]}+${#F[@]})); no files deleted"; fi
