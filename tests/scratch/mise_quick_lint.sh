#!/usr/bin/env bash
# mise_quick_lint.sh - writes .github/mise/quick-lint/mise.lock for linux-x64
# and then runs the install ci.yml's quick lint job runs, so the job's steps
# are exercised here before a push. mise works in a scratch tree under $TMPDIR,
# outside the checkout (the root mise.toml would join the config otherwise),
# with its own data, cache, state and config dirs, so nothing of the machine's
# mise is read or written. The tree is removed at exit.
#
#   bash tests/scratch/mise_quick_lint.sh
#
# Output goes to the terminal and to local/mise_quick_lint.log, which ends with
# the line "handed: exit N": 0 when the lock was written and every tool
# installed --locked and ran.
set -uo pipefail

root="$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)"
cd "$root" || exit 2
log="$root/local/mise_quick_lint.log"
mkdir -p local
: >"$log"
src=.github/mise/quick-lint
# made here, not in main: main runs in the pipeline's subshell, where this
# shell's EXIT trap would never see it
tree="$(mktemp -d "${TMPDIR:-/tmp}/hi.mise_quick_lint.XXXXXX")" || exit 2

function cleanup() {
  case "$tree" in
  */hi.mise_quick_lint.??????) rm -rf -- "$tree" ;;
  esac
}
trap cleanup EXIT INT TERM HUP

function main() {
  local work bins
  work="$tree/work"
  mkdir -p "$work" "$tree/config" || return 2
  cp "$src/mise.toml" "$work/" || return 2
  export MISE_DATA_DIR="$tree/data" MISE_CACHE_DIR="$tree/cache" MISE_STATE_DIR="$tree/state"
  export MISE_CONFIG_DIR="$tree/config" MISE_GLOBAL_CONFIG_FILE="$tree/config/config.toml"
  export MISE_TRUSTED_CONFIG_PATHS="$work" MISE_YES=1
  TIMEFORMAT='took %Rs'
  mise --version || return 2

  printf '\n== mise lock --platform linux-x64\n'
  time (cd "$work" && mise lock --platform linux-x64) || return 1
  cp "$work/mise.lock" "$src/mise.lock" || return 2
  printf 'wrote %s/mise.lock\n' "$src"

  printf '\n== mise install --locked, cold\n'
  time (cd "$work" && mise install --locked) || return 1
  printf '\n== mise install --locked, warm\n'
  time (cd "$work" && mise install --locked) || return 1

  printf '\n== the bin paths ci.yml puts on PATH\n'
  bins="$(cd "$work" && mise bin-paths)" || return 1
  printf '%s\n' "$bins"
  PATH="$(printf '%s' "$bins" | tr '\n' ':'):$PATH"
  printf '\n== each tool, from those paths\n'
  actionlint --version | head -n 1 || return 1
  freeze --version || return 1
  gitleaks version || return 1
  hadolint --version || return 1
  rg --pcre2-version | head -n 1 || return 1
  shellcheck --version | sed -n '2p' || return 1
  zizmor --version || return 1
}

main 2>&1 | tee -a "$log"
rc="${PIPESTATUS[0]}"
printf '\nhanded: exit %s\n' "$rc" >>"$log"
exit "$rc"
