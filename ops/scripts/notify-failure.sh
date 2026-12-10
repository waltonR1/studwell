#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID == 0 ]]
config=${NOTIFY_CONFIG:-/etc/studwell/alert.env}
[[ -f "$config" && $(stat -c '%u:%a' "$config") == 0:600 ]]
source "$config"
unit=${1:?Expected failed unit name}
[[ "$unit" =~ ^[a-zA-Z0-9_.@:-]{1,180}$ ]]
for address in "$ALERT_FROM" "$ALERT_TO"; do
  [[ "$address" =~ ^[a-zA-Z0-9._+%-]+@[a-zA-Z0-9.-]+$ ]]
done
[[ -f "$SMTP_CONFIG" && $(stat -c '%u:%a' "$SMTP_CONFIG") == 0:600 ]]
details=$(systemctl show "$unit" -p ActiveState -p Result -p ExecMainStatus --no-pager 2>/dev/null || true)
{
  printf 'From: %s\nTo: %s\nSubject: [STUDWELL] %s failed on %s\n\n' "$ALERT_FROM" "$ALERT_TO" "$unit" "$(hostname)"
  printf 'unit=%s\nhost=%s\ntime=%s\n%s\n' "$unit" "$(hostname)" "$(date -Is)" "$details"
  printf 'Inspect the service journal on the server. Secrets and journal contents are not included.\n'
} | /usr/bin/msmtp --file="$SMTP_CONFIG" --read-envelope-from -t
