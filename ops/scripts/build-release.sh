#!/usr/bin/env bash
# Internal helper: called with maintenance lock held.
build_release() {
  local commit="$1" dest="$2"
  [[ "$commit" =~ ^[0-9a-f]{40}$ && ! -e "$dest" ]]
  mkdir "$dest"
  git -C "$BASE/app" archive "$commit" | tar -x -C "$dest"
  (
    cd "$dest"
    printf 'telemetry.enabled=false\n' > .nuxtrc
    npm ci --include=dev --no-audit --no-fund --prefer-offline
    npm run runtime:check
    NODE_OPTIONS=--max-old-space-size=4096 npm run build
    test -s .output/server/index.mjs
    test -s .output/server/task-worker.mjs
    printf 'release_id=%s\ngit_commit=%s\ngit_branch=%s\ncreated_at=%s\nnode_version=%s\nnpm_version=%s\n' "$(basename "$dest")" "$commit" "$BRANCH" "$(date -Is)" "$(node -v)" "$(npm -v)" > .release-info
  )
  # Production runtime account shares the deployment group, but cannot write code.
  if [[ "$APP_USER" != "$(id -un)" ]]; then chmod -R g+rX,g-w,o-rwx "$dest"; fi
}
fetch_commit() {
  git -C "$BASE/app" fetch origin "refs/heads/$BRANCH:refs/remotes/origin/$BRANCH" >&2 || return 1
  git -C "$BASE/app" rev-parse "refs/remotes/origin/$BRANCH"
}
resolve_commit() {
  local latest candidate
  latest=$(fetch_commit) || return 1
  if [[ -z ${1:-} ]]; then printf '%s\n' "$latest"; return; fi
  [[ "$1" =~ ^[0-9a-f]{40}$ ]] || { echo 'Use a full 40-character commit SHA.' >&2; return 1; }
  candidate=$(git -C "$BASE/app" rev-parse --verify "$1^{commit}") || return 1
  git -C "$BASE/app" merge-base --is-ancestor "$candidate" "refs/remotes/origin/$BRANCH" || return 1
  printf '%s\n' "$candidate"
}
