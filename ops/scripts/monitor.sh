#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID == 0 ]]
config=${MONITOR_CONFIG:-/etc/studwell/monitor.env}
[[ -f "$config" && $(stat -c '%u:%a' "$config") == 0:600 ]]
source "$config"
[[ "$MONITOR_URL" == https://* && "$TLS_DOMAIN" =~ ^[a-zA-Z0-9.-]+$ ]]
for number in "$TLS_MIN_VALIDITY" "$MAX_DISK_PERCENT" "$MAX_BACKUP_AGE"; do [[ "$number" =~ ^[0-9]+$ ]]; done
[[ "$MAX_DISK_PERCENT" -gt 0 && "$MAX_DISK_PERCENT" -le 100 ]]
rc=0
fail() { echo "[FAIL] $1" >&2; rc=1; }
for unit in $CHECK_UNITS; do systemctl is-active --quiet "$unit" || fail "inactive unit: $unit"; done
for flag in -P -Pi; do
  used=$(df "$flag" "$DISK_PATH" | awk 'NR==2 {gsub(/%/,"",$5);print $5}')
  [[ "$used" =~ ^[0-9]+$ ]] || exit 1
  ((used < MAX_DISK_PERCENT)) || fail "disk/inode threshold reached: $DISK_PATH $flag"
done
if [[ -n "$BACKUP_ROOT" ]]; then
  newest=0
  for manifest in "$BACKUP_ROOT"/*/SHA256SUMS; do
    [[ -f "$manifest" ]] || continue
    stamp=$(stat -c %Y "$manifest")
    ((stamp <= newest)) || newest=$stamp
  done
  ((newest > 0 && newest <= $(date +%s) && $(date +%s) - newest < MAX_BACKUP_AGE)) || fail 'local backup missing or too old'
fi
if [[ -n "${OFFSITE_STAMP:-}" ]]; then
  stamp=0
  if [[ -f "$OFFSITE_STAMP" ]]; then read -r stamp < "$OFFSITE_STAMP"; fi
  [[ "$stamp" =~ ^[0-9]+$ ]] || stamp=0
  ((stamp > 0 && stamp <= $(date +%s) && $(date +%s) - stamp < MAX_BACKUP_AGE)) || fail 'offsite backup missing or too old'
fi
curl_args=(--noproxy '*' --fail --silent --show-error --max-time 15 --cacert "$TLS_CA_FILE" --output /dev/null)
connect="$TLS_DOMAIN:443"
if [[ -n "${TLS_CONNECT:-}" ]]; then
  # Isolated VM tests only; external monitoring must use actual DNS.
  [[ "$TLS_CONNECT" =~ ^[0-9.]+$ ]]
  curl_args+=(--resolve "$TLS_DOMAIN:443:$TLS_CONNECT")
  connect="$TLS_CONNECT:443"
fi
curl "${curl_args[@]}" "$MONITOR_URL" || fail 'HTTPS probe failed'
certificate=$(mktemp)
trap 'rm -f -- "$certificate"' EXIT
if timeout 15 openssl s_client -connect "$connect" -servername "$TLS_DOMAIN" -verify_hostname "$TLS_DOMAIN" -verify_return_error -CAfile "$TLS_CA_FILE" -ignore_unexpected_eof </dev/null >"$certificate" 2>/dev/null; then
  openssl x509 -in "$certificate" -noout -checkend "$TLS_MIN_VALIDITY" || fail 'certificate expires too soon'
else
  fail 'certificate connection/verification failed'
fi
((rc != 0)) || echo '[SUCCESS] Service, capacity, backup freshness and HTTPS checks passed.'
exit "$rc"
