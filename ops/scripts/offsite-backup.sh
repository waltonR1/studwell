#!/usr/bin/env bash
set -Eeuo pipefail
source /srv/studwell/scripts/common.sh
lock
log_to offsite
set -a
source "$BASE/config/restic.env"
set +a
[[ "$RESTIC_REPOSITORY" == sftp:* && "$RESTIC_PASSWORD_FILE" == /* ]]
[[ -f "$RESTIC_PASSWORD_FILE" && $(stat -c %a "$RESTIC_PASSWORD_FILE") == 600 ]]
backup=''
for candidate in "$BASE"/backups/studwell-[0-9]*; do
  [[ -d "$candidate" && ! -L "$candidate" && -f "$candidate/SHA256SUMS" ]] || continue
  backup=$candidate
done
[[ -n "$backup" ]] || { echo 'No complete local backup'; exit 1; }
(cd "$backup"; sha256sum -c SHA256SUMS)
restic backup "$backup" --tag studwell --host "$(hostname)"
date +%s > "$BASE/logs/.offsite-success.tmp"
mv -f "$BASE/logs/.offsite-success.tmp" "$BASE/logs/offsite-success"
echo '[SUCCESS] Encrypted offsite snapshot written; verify restore from the backup host.'
