#!/usr/bin/env bash
# Linux isolation tests. All service/DB/build commands are mocks; no sudo required.
set -Eeuo pipefail
OPS=$(cd -- "$(dirname -- "$0")/.." && pwd)
TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/studwell-ops-test.XXXXXXXX")
export TEST_ROOT
trap 'echo "Test artifacts retained: $TEST_ROOT"' EXIT
mkdir -p "$TEST_ROOT/bin"
cat > "$TEST_ROOT/bin/systemctl" <<'MOCK'
#!/usr/bin/env bash
set -eu
case "$1" in
 show)
   if [[ "$*" == *MainPID* ]]; then echo 999999; else cat "$CASE/state"; fi ;;
 is-active) [[ $(cat "$CASE/state") == active ]] ;;
 stop) echo inactive > "$CASE/state" ;;
 start|restart)
   if [[ -f "$CASE/simulate-cwd-race" ]]; then touch "$CASE/starting"; rm -f "$CASE/http-ready"; fi
   r=$(/usr/bin/readlink -f "$CASE/current")
   if [[ -f "$r/fail-start" ]]; then echo failed > "$CASE/state"; exit 1; fi
   echo "$r" > "$CASE/running"; echo active > "$CASE/state" ;;
 reset-failed|enable) : ;;
 *) exit 1 ;;
esac
MOCK
cat > "$TEST_ROOT/bin/sudo" <<'MOCK'
#!/usr/bin/env bash
set -eu
[[ ${1:-} != -v ]] || exit 0
[[ ${1:-} != -n ]] || shift
if [[ ${1:-} == -u ]]; then
  [[ ${2:-} == fixture-app && ${3:-} == /usr/local/libexec/studwell/runtime-cwd.sh ]]
  shift 3
  [[ $# == 0 ]]
  exec readlink -f /proc/999999/cwd
fi
if [[ $1 == /usr/bin/systemctl ]]; then shift; exec systemctl "$@"; fi
exec "$@"
MOCK
cat > "$TEST_ROOT/bin/readlink" <<'MOCK'
#!/usr/bin/env bash
if [[ "$*" == *'/proc/999999/cwd'* ]]; then
  [[ ! -f "$CASE/starting" || -f "$CASE/http-ready" ]] || exit 1
  cat "$CASE/running"
else exec /usr/bin/readlink "$@"; fi
MOCK
cat > "$TEST_ROOT/bin/curl" <<'MOCK'
#!/usr/bin/env bash
if [[ $(cat "$CASE/state") == active ]]; then touch "$CASE/http-ready"; printf 200; else printf 503; fi
MOCK
cat > "$TEST_ROOT/bin/npm" <<'MOCK'
#!/usr/bin/env bash
set -eu
case "$*" in
 ci*) [[ ! -f fail-build ]]; mkdir -p node_modules ;;
 'run build') mkdir -p .output/server; echo fixture > .output/server/index.mjs; echo fixture > .output/server/task-worker.mjs ;;
 'run db:migrate -- --dry-run') echo '[DB] 待执行迁移 []' ;;
 'run db:migrate') [[ ! -f fail-migrate ]]; echo migrated > "$CASE/migrated" ;;
 'run db:check:ready') [[ ! -f fail-ready ]] ;;
 'run runtime:check'|'run db:check'|'run db:sync:rbac'|'run db:init'*|'run db:site'*|'run search:index') : ;;
 -v) echo fixture ;;
 *) echo "Unexpected npm command: $*" >&2; exit 1 ;;
esac
MOCK
cat > "$TEST_ROOT/bin/mysqldump" <<'MOCK'
#!/usr/bin/env bash
echo '-- isolated fixture dump'
MOCK
cat > "$TEST_ROOT/bin/mysql" <<'MOCK'
#!/usr/bin/env bash
echo fixture
MOCK
chmod 750 "$TEST_ROOT/bin/"*
export PATH="$TEST_ROOT/bin:/usr/local/bin:/usr/bin:/bin"
new_case() {
  CASE="$TEST_ROOT/$1"; export CASE
  mkdir -p "$CASE"/{scripts,app,config,backups,releases,logs,media,.data,search}
  for f in "$OPS/scripts/"*.sh; do
    sed -e "s|/srv/studwell|$CASE|g" -e "s|export PATH=/usr/local/bin:/usr/bin:/bin|export PATH=$TEST_ROOT/bin:/usr/local/bin:/usr/bin:/bin|" "$f" > "$CASE/scripts/$(basename "$f")"
  done
  chmod 750 "$CASE/scripts/"*.sh
  printf 'DATABASE=fixture\nBRANCH=master\nHEALTH_PATH=/en\n' > "$CASE/config/maintenance.env"
  touch "$CASE/config/"{runtime.env,migration.env,backup.cnf}
  OLD="$CASE/releases/20260101-000000-aaaaaaa"
  make_release "$OLD"
  ln -s "$OLD" "$CASE/current"
  echo active > "$CASE/state"; echo "$OLD" > "$CASE/running"
  git -C "$CASE/app" init -q -b master
  git -C "$CASE/app" config user.name fixture
  git -C "$CASE/app" config user.email fixture@example.invalid
  cp "$OLD/package.json" "$CASE/app/package.json"
  cp -r "$OLD/drizzle" "$CASE/app/drizzle"
  git -C "$CASE/app" add .; git -C "$CASE/app" commit -qm fixture
  git -C "$CASE/app" remote add origin "$CASE/app"
  SHA=$(git -C "$CASE/app" rev-parse HEAD)
  export SHA
}
make_release() {
  mkdir -p "$1"/{.output/server,node_modules,drizzle}
  echo fixture > "$1/.output/server/index.mjs"
  echo fixture > "$1/.output/server/task-worker.mjs"
  echo fixture > "$1/drizzle/0000.sql"
  echo 'git_commit=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' > "$1/.release-info"
  echo '{"scripts":{"db:check:ready":"fixture"}}' > "$1/package.json"
  touch "$1/.release-verified"
}
change_source() {
  touch "$CASE/app/$1"; git -C "$CASE/app" add .; git -C "$CASE/app" commit -qm "$1"
  SHA=$(git -C "$CASE/app" rev-parse HEAD)
}
expect_failure() { if "$@"; then echo 'Expected failure' >&2; exit 1; fi; }
passed() { echo "[PASS] $1"; }
new_case publish
"$CASE/scripts/deploy.sh" --commit "$SHA"
[[ $(/usr/bin/readlink -f "$CASE/current") != "$OLD" && $(cat "$CASE/state") == active ]]
[[ -f "$CASE/current/.release-verified" ]]
passed 'pinned publish and inherited backup lock'
new_case runtime-account
printf 'APP_USER=fixture-app\n' >> "$CASE/config/maintenance.env"
"$CASE/scripts/deploy.sh" --commit "$SHA"
[[ $(/usr/bin/readlink -f "$CASE/current") != "$OLD" && $(cat "$CASE/state") == active ]]
[[ $(stat -c %a "$CASE/current/.output/server/index.mjs") == 640 ]]
passed 'separate runtime account: cwd check and read-only group access to new release'
new_case startup-race
touch "$CASE/simulate-cwd-race"
"$CASE/scripts/deploy.sh" --commit "$SHA"
[[ $(/usr/bin/readlink -f "$CASE/current") != "$OLD" && $(cat "$CASE/state") == active ]]
passed 'startup waits for HTTP before checking process working directory'
new_case build-failure
change_source fail-build
expect_failure "$CASE/scripts/deploy.sh" --commit "$SHA"
[[ $(/usr/bin/readlink -f "$CASE/current") == "$OLD" && $(cat "$CASE/state") == active ]]
passed 'build failure keeps old service'
new_case start-failure
change_source fail-start
expect_failure "$CASE/scripts/deploy.sh" --commit "$SHA"
[[ $(/usr/bin/readlink -f "$CASE/current") == "$OLD" && $(cat "$CASE/state") == active ]]
passed 'start failure automatically restores old code'
new_case pending
change_source fail-ready
expect_failure "$CASE/scripts/deploy.sh" --commit "$SHA"
[[ $(/usr/bin/readlink -f "$CASE/current") == "$OLD" && $(cat "$CASE/state") == active ]]
passed 'pending/invalid DB stops before service stop'
new_case recovery
TARGET="$CASE/releases/20260102-000000-bbbbbbb"; make_release "$TARGET"
echo failed > "$CASE/state"
expect_failure "$CASE/scripts/rollback.sh" "$(basename "$TARGET")"
"$CASE/scripts/rollback.sh" --recover "$(basename "$TARGET")" <<<"$(basename "$TARGET")"
[[ $(/usr/bin/readlink -f "$CASE/current") == "$TARGET" && $(cat "$CASE/state") == active ]]
passed 'failed service recovery, ordinary rollback rejects'
new_case resume
echo failed > "$CASE/state"
"$CASE/scripts/first-release.sh" --resume-start
[[ $(cat "$CASE/state") == active ]]
passed 'first release resume-start'
new_case retention
for n in 02 03 04 05; do make_release "$CASE/releases/202601$n-000000-bbbbbbb"; done
mkdir "$CASE/releases/20250101-000000-ccccccc"
"$CASE/scripts/cleanup.sh" --dry-run
[[ -d "$CASE/releases/20260102-000000-bbbbbbb" ]]
"$CASE/scripts/cleanup.sh" --apply
[[ ! -e "$CASE/releases/20260102-000000-bbbbbbb" && -d "$OLD" && -d "$CASE/releases/20250101-000000-ccccccc" ]]
passed 'retention removes old verified release, protects current and incomplete'
new_case backup-retention
for n in 01 02 03 04 05; do
  d="$CASE/backups/studwell-202601$n-000000"; mkdir "$d"
  printf fixture | gzip > "$d/database.sql.gz"
  tar -czf "$d/persistent.tar.gz" -C "$CASE" media
  echo fixture > "$d/metadata.txt"
  (cd "$d"; sha256sum database.sql.gz persistent.tar.gz metadata.txt > SHA256SUMS)
  touch -d '10 days ago' "$d"
done
"$CASE/scripts/cleanup.sh" --dry-run
[[ -d "$CASE/backups/studwell-20260101-000000" ]]
"$CASE/scripts/cleanup.sh" --apply
[[ ! -e "$CASE/backups/studwell-20260101-000000" && ! -e "$CASE/backups/studwell-20260102-000000" && -d "$CASE/backups/studwell-20260103-000000" ]]
echo corrupt >> "$CASE/backups/studwell-20260103-000000/metadata.txt"
expect_failure "$CASE/scripts/cleanup.sh" --apply
[[ -d "$CASE/backups/studwell-20260103-000000" ]]
passed 'backup retention protects latest three; corruption aborts deletion'
new_case lock-busy
exec 9>>"$CASE/.maintenance.lock"
flock -nx 9
expect_failure "$CASE/scripts/deploy.sh" --commit "$SHA"
[[ $(cat "$CASE/state") == active ]]
flock -u 9; exec 9>&-
passed 'busy maintenance lock rejects deployment'
new_case migration-failure
change_source fail-migrate
expect_failure bash -c 'printf "MIGRATE\n" | script -q -e -c "$CASE/scripts/migrate-release.sh --commit $SHA" /dev/null'
[[ $(cat "$CASE/state") == inactive && $(/usr/bin/readlink -f "$CASE/current") == "$OLD" ]]
passed 'migration failure leaves service stopped without automatic code rollback'
new_case migration-success
bash -c 'printf "MIGRATE\n" | script -q -e -c "$CASE/scripts/migrate-release.sh --commit $SHA" /dev/null'
[[ -f "$CASE/migrated" && $(cat "$CASE/state") == active && $(/usr/bin/readlink -f "$CASE/current") != "$OLD" ]]
passed 'successful migration switches to new release'
new_case migration-start-failure
change_source fail-start
expect_failure bash -c 'printf "MIGRATE\n" | script -q -e -c "$CASE/scripts/migrate-release.sh --commit $SHA" /dev/null'
[[ -f "$CASE/migrated" && $(cat "$CASE/state") == inactive && $(/usr/bin/readlink -f "$CASE/current") != "$OLD" ]]
passed 'post-migration startup failure does not restart old code'
echo '[SUCCESS] All isolated operations tests passed.'
