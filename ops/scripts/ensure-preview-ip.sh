#!/usr/bin/env bash
# Install root-owned. Never changes DHCP, DNS, gateway, or the primary address.
set -Eeuo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $EUID == 0 && $# == 0 ]]
config=/etc/studwell/preview-ip.env
[[ -f "$config" && $(stat -c '%u:%a' "$config") == 0:600 ]] || { echo 'Expected root:0600 preview-ip.env' >&2; exit 1; }
source "$config"
valid_ipv4() {
  [[ "$1" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
  local part
  for part in ${1//./ }; do
    [[ "$part" =~ ^(0|[1-9][0-9]{0,2})$ && "$part" -le 255 ]] || return 1
  done
}
[[ "$INTERFACE" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.:-]{0,14}$ ]]
valid_ipv4 "$PRIMARY_IP" && valid_ipv4 "$PREVIEW_IP"
[[ "$PRIMARY_IP" != "$PREVIEW_IP" && "$PREFIX" =~ ^([1-9]|[12][0-9]|30)$ ]]
first=${PREVIEW_IP%%.*}
[[ "$first" -gt 0 && "$first" -lt 224 && "$first" != 127 ]]
exec 9>/run/studwell-preview-ip.lock
flock -x 9
addresses=$(ip -o -4 addr show dev "$INTERFACE" | awk '{print $4}')
if grep -Fxq "$PREVIEW_IP/$PREFIX" <<< "$addresses"; then exit 0; fi
for address in $addresses; do
  [[ ${address%/*} != "$PREVIEW_IP" ]] || { echo 'Address exists with another prefix' >&2; exit 1; }
done
route=$(ip -4 route get "$PREVIEW_IP")
[[ " $route " == *" dev $INTERFACE "* && " $route " != *' via '* && "$route" != broadcast\ * && "$route" != local\ * ]] || { echo 'Preview IP must be a directly connected unicast LAN address' >&2; exit 1; }
arping -D -I "$INTERFACE" -c 3 -w 5 "$PREVIEW_IP"
suffix=studwell
room=$((15 - ${#INTERFACE} - 1))
if ((room > 0)); then
  ip addr add "$PREVIEW_IP/$PREFIX" dev "$INTERFACE" label "$INTERFACE:${suffix:0:room}"
else
  ip addr add "$PREVIEW_IP/$PREFIX" dev "$INTERFACE"
fi
printf '%s %s\n' "$INTERFACE" "$PREVIEW_IP/$PREFIX" > /run/studwell-preview-ip.owned
echo '[SUCCESS] Additional LAN preview address present'
