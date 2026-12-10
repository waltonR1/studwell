#!/usr/bin/env bash
# Installed root-owned, executed as the restricted runtime account.
set -Eeuo pipefail
[[ $# == 0 ]]
pid=$(/usr/bin/systemctl show studwell.service -p MainPID --value)
[[ "$pid" =~ ^[1-9][0-9]*$ ]]
exec /usr/bin/readlink -f "/proc/$pid/cwd"
