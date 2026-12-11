#!/usr/bin/env bash
# Root is needed only for ownership checks. Network commands are isolated mocks.
set -Eeuo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo; all network operations are mocked.' >&2; exit 1; }
OPS=$(cd -- "$(dirname -- "$0")/.." && pwd)
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
mkdir "$root/bin"
cat > "$root/bin/ip" <<'MOCK'
#!/usr/bin/env bash
set -eu
case "$*" in
 '-o -4 addr show dev test0') cat "$PREVIEW_CASE/addresses" ;;
 '-4 route get 192.168.1.60') cat "$PREVIEW_CASE/route" ;;
 'addr add 192.168.1.60/24 dev test0 label test0:studwell')
   echo add >> "$PREVIEW_CASE/actions"
   echo '2: test0 inet 192.168.1.60/24 scope global test0' >> "$PREVIEW_CASE/addresses" ;;
 *) echo 'Unexpected mock IP operation' >&2; exit 2 ;;
esac
MOCK
cat > "$root/bin/arping" <<'MOCK'
#!/usr/bin/env bash
set -eu
echo probe >> "$PREVIEW_CASE/actions"
[[ ! -f "$PREVIEW_CASE/conflict" ]]
sleep 0.1
MOCK
chmod 0755 "$root/bin/"*
new_case() {
  PREVIEW_CASE="$root/$1"; export PREVIEW_CASE
  mkdir "$PREVIEW_CASE"
  printf 'INTERFACE=test0\nPRIMARY_IP=192.168.1.50\nPREVIEW_IP=192.168.1.60\nPREFIX=24\n' > "$PREVIEW_CASE/config"
  chmod 0600 "$PREVIEW_CASE/config"
  echo '2: test0 inet 192.168.1.50/24 scope global test0' > "$PREVIEW_CASE/addresses"
  echo '192.168.1.60 dev test0 src 192.168.1.50' > "$PREVIEW_CASE/route"
  : > "$PREVIEW_CASE/actions"
  sed -e "s|/etc/studwell/preview-ip.env|$PREVIEW_CASE/config|g" \
    -e "s|/run/studwell-preview-ip.lock|$PREVIEW_CASE/lock|g" \
    -e "s|/run/studwell-preview-ip.owned|$PREVIEW_CASE/owned|g" \
    -e "s|export PATH=.*|export PATH=$root/bin:/usr/sbin:/usr/bin:/sbin:/bin|" \
    "$OPS/scripts/ensure-preview-ip.sh" > "$PREVIEW_CASE/ensure.sh"
}
reject() { if bash "$PREVIEW_CASE/ensure.sh"; then echo 'Unexpected success' >&2; exit 1; fi; }
new_case add
bash "$PREVIEW_CASE/ensure.sh"
grep -Fxq 'test0 192.168.1.60/24' "$PREVIEW_CASE/owned"
[[ $(grep -c '^add$' "$PREVIEW_CASE/actions") == 1 ]]
echo '[PASS] Add after conflict probe, preserve primary, record ownership'
new_case existing
echo '2: test0 inet 192.168.1.60/24 scope global test0' >> "$PREVIEW_CASE/addresses"
bash "$PREVIEW_CASE/ensure.sh"
[[ ! -s "$PREVIEW_CASE/actions" && ! -e "$PREVIEW_CASE/owned" ]]
echo '[PASS] Existing address is not re-added or claimed'
new_case conflict
touch "$PREVIEW_CASE/conflict"
reject
! grep -q '^add$' "$PREVIEW_CASE/actions"
[[ ! -e "$PREVIEW_CASE/owned" ]]
echo '[PASS] Conflicting address is not added'
new_case permissions
chmod 0644 "$PREVIEW_CASE/config"
reject
[[ ! -s "$PREVIEW_CASE/actions" ]]
echo '[PASS] Writable/readable-by-others configuration rejected'
new_case invalid
sed -i 's/192.168.1.60/192.168.1.300/' "$PREVIEW_CASE/config"
reject
[[ ! -s "$PREVIEW_CASE/actions" ]]
echo '[PASS] Invalid IPv4 rejected'
new_case remote
echo '192.168.1.60 via 192.168.1.1 dev test0' > "$PREVIEW_CASE/route"
reject
[[ ! -s "$PREVIEW_CASE/actions" ]]
echo '[PASS] Non-local routed destination rejected'
new_case broadcast
echo 'broadcast 192.168.1.60 dev test0' > "$PREVIEW_CASE/route"
reject
[[ ! -s "$PREVIEW_CASE/actions" ]]
echo '[PASS] Broadcast route rejected'
new_case prefix
echo '2: test0 inet 192.168.1.60/16 scope global test0' >> "$PREVIEW_CASE/addresses"
reject
[[ ! -s "$PREVIEW_CASE/actions" ]]
echo '[PASS] Existing address with different mask rejected'
new_case primary
sed -i 's/PRIMARY_IP=192.168.1.50/PRIMARY_IP=192.168.1.60/' "$PREVIEW_CASE/config"
reject
[[ ! -s "$PREVIEW_CASE/actions" ]]
echo '[PASS] Primary/preview address collision rejected'
new_case concurrent
bash "$PREVIEW_CASE/ensure.sh" & first=$!
bash "$PREVIEW_CASE/ensure.sh" & second=$!
wait "$first"; wait "$second"
[[ $(grep -c '^add$' "$PREVIEW_CASE/actions") == 1 ]]
echo '[PASS] Concurrent service and dispatcher add once'
cat > "$root/bin/record-dispatch" <<'MOCK'
#!/usr/bin/env bash
echo called >> "$PREVIEW_CASE/dispatch"
MOCK
cat > "$root/bin/nmcli" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "${PREVIEW_NM_STATE:-100 (connected)}"
MOCK
chmod 0755 "$root/bin/record-dispatch" "$root/bin/nmcli"
sed -e "s|/etc/studwell/preview-ip.env|$PREVIEW_CASE/config|g" \
  -e "s|export PATH=.*|export PATH=$root/bin:/usr/sbin:/usr/bin:/sbin:/bin|" \
  -e "s|/usr/local/libexec/studwell/ensure-preview-ip.sh|$root/bin/record-dispatch|g" \
  "$OPS/templates/studwell-preview-ip-dispatcher" > "$PREVIEW_CASE/dispatcher"
bash "$PREVIEW_CASE/dispatcher" test0 down
bash "$PREVIEW_CASE/dispatcher" other0 up
[[ ! -f "$PREVIEW_CASE/dispatch" ]]
for event in up dhcp4-change reapply; do bash "$PREVIEW_CASE/dispatcher" test0 "$event"; done
[[ $(wc -l < "$PREVIEW_CASE/dispatch") == 3 ]]
echo '[PASS] Dispatcher filters interface and handles supported events only'
for event in dhcp4-change reapply up; do
  PREVIEW_NM_STATE='70 (connecting)' bash "$PREVIEW_CASE/dispatcher" test0 "$event"
done
[[ $(wc -l < "$PREVIEW_CASE/dispatch") == 3 ]]
echo '[PASS] Initial DHCP/reapply events cannot add an address before activation'
echo '[SUCCESS] Preview IP isolated checks passed; no real network calls'
