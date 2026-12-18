#!/usr/bin/env bash
# The quick lint: the lint group's single-file checks, by the same commands,
# over the files changed since the last push - shellcheck, shfmt,
# checkbashisms, typos, markdownlint, and prettier. It starts no container,
# runs no suite and no part of hi, and reads no `_HI_*`. The repo-consistency
# sweeps (drift, dialects) and every check over the whole tree stay the lint
# group's: `tests/test_runner.sh --group lint`.
#
# Usage: tests/check.sh --fast
#
# Changed: against the branch's upstream (HEAD where it has none), with what
# is uncommitted or untracked, less what the lint group leaves out
# (tests/scratch/, .claude/, dist/). A check with none of its files changed
# does not run, and one whose tool is not installed is a skip. Prints a row
# per check and a failed check's output; exits 1 when one failed. The tools are
# the ones on PATH, at whatever version: a finding CI does not repeat is the
# version's (.config/mise/mise.lock has the pins; `mise install` fetches them).
#
# Under -x, shellcheck follows a `source` of the config directory into the
# sourcing file itself until memory runs out (tests/lint/shellcheck_test.sh
# has the measurement), so the lint group's precondition runs here first, over
# the changed files: one such source with no directive above it fails the
# check, and shellcheck does not start.
set -uo pipefail

root="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$root" || exit 2

if [ "${1:-}" != --fast ] || [ $# -ne 1 ]; then
  printf 'usage: tests/check.sh --fast\n' >&2
  exit 2
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/hi.check.XXXXXX")" || exit 2
# shellcheck disable=SC2329 # the trap calls it
function cleanup() {
  case "$tmp" in
  */hi.check.??????) rm -r -- "$tmp" ;;
  esac
}
trap cleanup EXIT

# changed - the changed files, NUL-separated
function changed() {
  local base=HEAD
  # before a first commit, every file
  if ! git rev-parse --quiet --verify HEAD >/dev/null 2>&1; then
    git ls-files -z --cached --others --exclude-standard
    return
  fi
  if git rev-parse --quiet --verify '@{upstream}' >/dev/null 2>&1; then
    base="$(git merge-base HEAD '@{upstream}')" || base=HEAD
  fi
  git diff -z --name-only --diff-filter=d "$base" --
  git ls-files -z --others --exclude-standard
}
files=()
while IFS= read -r -d '' f; do
  case "$f" in tests/scratch/* | .claude/* | dist/*) continue ;; esac
  if [ -f "$f" ]; then files+=("$f"); fi
done < <(changed)

# pick <pattern...> - fills `picked` with the changed files a pattern matches
# (a * crosses /)
picked=()
function pick() {
  local f pattern
  picked=()
  for f in ${files[@]+"${files[@]}"}; do
    for pattern in "$@"; do
      # shellcheck disable=SC2053 # the pattern is a glob on purpose
      if [[ $f == $pattern ]]; then
        picked+=("$f")
        break
      fi
    done
  done
}

# keep <test> - narrows `picked` to the files <test>, a function, passes
function keep() {
  local f
  local -a kept=()
  for f in ${picked[@]+"${picked[@]}"}; do
    if "$1" "$f"; then kept+=("$f"); fi
  done
  picked=(${kept[@]+"${kept[@]}"})
}
# The needle is split so this file does not hold the text it looks for.
# shellcheck disable=SC2016 # a literal to match for, not an expansion
needle='"$_HI_CONFIG'"_DIR/"
# unguarded <file> - prints "<file>:<line>" for each source of the config
# directory with no source directive for the linter in the six lines above
# it, as lint_config_dir_sources (tests/lint/shellcheck_test.sh) finds them
function unguarded() {
  local line stripped i=0 n total ok
  local -a lines=()
  grep -F -- "$needle" "$1" >/dev/null || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    lines[i]="$line"
    i=$((i + 1))
  done <"$1"
  total="$i"
  for ((i = 0; i < total; i++)); do
    stripped="${lines[i]#"${lines[i]%%[![:space:]]*}"}"
    case "$stripped" in '#'*) continue ;; esac
    case "$stripped" in
    "source $needle"* | ". $needle"* | \
      *"&& source $needle"* | *"&& . $needle"* | \
      *"; source $needle"* | *"; . $needle"*) ;;
    *) continue ;;
    esac
    ok=""
    for ((n = 1; n <= 6 && i - n >= 0; n++)); do
      case "${lines[i - n]}" in
      *'# shellcheck source='*)
        ok=1
        break
        ;;
      esac
    done
    [ -n "$ok" ] || printf '%s:%s\n' "$1" "$((i + 1))"
  done
}
# shellcheck disable=SC2329 # keep calls these by name
function not_aliases() {
  [ "$1" != common/aliases.sh ]
}
# shellcheck disable=SC2329
function sh_shebang() {
  local shebang
  IFS= read -r shebang <"$1" 2>/dev/null || shebang=""
  case "$shebang" in '#!/bin/sh'*) return 0 ;; esac
  return 1
}
# typos passes over a hidden file or folder unless handed it, which the lint
# group's run over the tree never does
# shellcheck disable=SC2329
function not_hidden() {
  case "/$1" in */.*) return 1 ;; esac
}

failed=0
# run <check> <tool> <command...> - the command as the check's row, where a
# file was picked and the tool is installed
function run() {
  local check="$1" tool="$2"
  shift 2
  if [ "${#picked[@]}" -eq 0 ]; then
    printf '%-14s %-5s %s\n' "$check" - "none of its files changed"
  elif ! command -v "$tool" >/dev/null 2>&1; then
    printf '%-14s %-5s %s\n' "$check" skip "$tool is not installed"
  elif "$@" ${picked[@]+"${picked[@]}"} >"$tmp/log" 2>&1; then
    printf '%-14s %-5s %s\n' "$check" ok "${#picked[@]} changed"
  else
    failed=1
    printf '%-14s %-5s %s\n' "$check" FAIL "${#picked[@]} changed"
    cat "$tmp/log"
  fi
}

# the Markdown tools `npm ci --prefix .github` installs
node=.github/node_modules/.bin

pick '*.sh'
open=""
for f in ${picked[@]+"${picked[@]}"}; do
  open="$open$(unguarded "$f")"
done
if [ -n "$open" ]; then
  failed=1
  printf '%-14s %-5s %s\n' shellcheck FAIL "not run: a source of the config directory with no directive above it"
  printf '%s\n' "$open"
else
  run shellcheck shellcheck shellcheck -x -S style
fi
keep not_aliases
run shfmt shfmt shfmt -d
pick '*.sh'
keep sh_shebang
run checkbashisms checkbashisms checkbashisms
pick '*'
keep not_hidden
run typos typos typos --format brief --config .typos.toml --force-exclude
# node_modules is ignored, so no file of it is listed
pick '*.md'
run markdownlint "$node/markdownlint-cli2" "$node/markdownlint-cli2"
run prettier "$node/prettier" "$node/prettier" --check --plugin ./.github/prettier-plugin-docs.mjs

exit "$failed"
