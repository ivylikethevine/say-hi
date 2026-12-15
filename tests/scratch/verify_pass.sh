#!/usr/bin/env bash
# verify_pass.sh - the checks over this checkout, with no inherited _HI_*:
# tests/check.sh --fast, then the fast and ci groups, the lint group and the
# bench group, stopping at the first that fails. Each step's output goes to
# local/verify/<step>.log, and a row a step to the terminal and
# local/verify/summary.log, under a row for the shellcheck on PATH.
#
#   bash tests/scratch/verify_pass.sh
#   bash tests/scratch/verify_pass.sh e2e       # the e2e and backends groups too
#   bash tests/scratch/verify_pass.sh backends  # the backends group alone
#
# It runs in a session of its own, with no controlling terminal, as a CI
# runner has none: from a terminal, the interactive shells the cases start
# (bash -ic, zsh -i) stop themselves for the terminal they are not in front
# of, and their suites sit until the runner's stall limit.
set -uo pipefail

[ -n "${HI_VERIFY_DETACHED:-}" ] || exec env HI_VERIFY_DETACHED=1 setsid -w bash "${BASH_SOURCE[0]}" "$@" </dev/null

root="$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)"
cd "$root" || exit 2
# shellcheck disable=SC2046 # one name a word
unset $(env | sed -n 's/^\(_HI_[A-Za-z0-9_]*\)=.*/\1/p')
export _HI_HOME="${root%/*}"
out="$root/local/verify"
mkdir -p "$out"
: >"$out/summary.log"
# the shellcheck on PATH, which a passing lint step does not name
printf '%-10s %s\n' shellcheck "$(shellcheck --version 2>/dev/null | awk '/^version:/ {print $2}')" | tee -a "$out/summary.log"

# step <name> <command...> - the command into local/verify/<name>.log, its
# row, and the end of the run where it failed
function step() {
  local name="$1" rc=0 said=ok
  shift
  "$@" >"$out/$name.log" 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || said="FAILED, exit $rc: local/verify/$name.log"
  printf '%-10s %s\n' "$name" "$said" | tee -a "$out/summary.log"
  [ "$rc" -eq 0 ] || exit "$rc"
}

if [ "${1:-}" = backends ]; then
  step backends tests/test_runner.sh --group backends
  exit 0
fi
step check tests/check.sh --fast
step fast-ci tests/test_runner.sh --group fast,ci
step lint tests/test_runner.sh --group lint
step bench tests/test_runner.sh --group bench
if [ "${1:-}" = e2e ]; then
  step e2e tests/test_runner.sh --group e2e
  step backends tests/test_runner.sh --group backends
fi
