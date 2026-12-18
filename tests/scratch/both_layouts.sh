#!/usr/bin/env bash
# both_layouts.sh - runs the suites that read the shared CI files against both
# layouts the mise switchover passes through: this checkout as it stands (the
# old shared files, uncommitted changes included), then a clone of it under
# $TMPDIR with the shared files of the sibling ci-shared checkout written in
# by that repo's own scripts/sync_local.sh, as its canary does. Nothing is
# written into this checkout but the log. The clone is removed at exit.
#
#   bash tests/scratch/both_layouts.sh
#
# Output goes to the terminal and to local/both_layouts.log, which ends with
# the line "handed: exit N": 0 when the lint group passed on the old layout
# and the suites below passed on both.
set -uo pipefail

root="$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)"
cd "$root" || exit 2
log="$root/local/both_layouts.log"
mkdir -p local
: >"$log"
shared="$(dirname "$root")/ci-shared"
suites=(drift tools packaging packaging_ci packaging_ci_release packaging_ci_workflows packaging_ci_scripts)
# made here, not in main: main runs in the pipeline's subshell, where this
# shell's EXIT trap would never see it
tree="$(mktemp -d "${TMPDIR:-/tmp}/hi.both_layouts.XXXXXX")" || exit 2

function cleanup() {
  case "$tree" in
  */hi.both_layouts.??????) rm -rf -- "$tree" ;;
  esac
}
trap cleanup EXIT INT TERM HUP

# run_suites <home> <args...> - the runner of <home>/say-hi, every inherited
# _HI_* cleared first
function run_suites() {
  local home="$1"
  shift
  env -u _HI_ROOT -u _HI_TEST_LIB $(env | sed -n 's/^\(_HI_[A-Za-z0-9_]*\)=.*/-u \1/p') \
    _HI_HOME="$home" "$home/say-hi/tests/test_runner.sh" "$@"
}

function main() {
  local rc=0
  [ -x "$shared/scripts/sync_local.sh" ] || {
    printf 'no ci-shared checkout at %s\n' "$shared"
    return 2
  }

  printf '== old layout: this checkout, the lint group\n'
  run_suites "$(dirname "$root")" --group lint || rc=1
  printf '\n== old layout: this checkout, the shared-file suites\n'
  run_suites "$(dirname "$root")" "${suites[@]}" || rc=1

  printf '\n== new layout: a clone with ci-shared files/ written in\n'
  git clone -q "$root" "$tree/say-hi" || return 2
  git -C "$root" diff HEAD --binary >"$tree/worktree.patch" || return 2
  [ ! -s "$tree/worktree.patch" ] || git -C "$tree/say-hi" apply --index "$tree/worktree.patch" || return 2
  git -C "$tree/say-hi" -c commit.gpgsign=false -c user.name=t -c user.email=t@t \
    commit -q -m "the working tree" || return 2
  # every other target's "no checkout" line is expected: the root holds say-hi alone
  bash "$shared/scripts/sync_local.sh" "$tree" || return 2
  printf '\n== new layout: the shared-file suites\n'
  run_suites "$tree" "${suites[@]}" || rc=1
  return "$rc"
}

main 2>&1 | tee -a "$log"
rc="${PIPESTATUS[0]}"
printf '\nhanded: exit %s\n' "$rc" >>"$log"
exit "$rc"
