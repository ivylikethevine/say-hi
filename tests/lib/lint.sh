#!/usr/bin/env bash
# The lint infra more than one tests/lint/*_test.sh needs: the file-listing
# sweep, the counted-file suite protocol (begin/halves/end below) that every
# lint suite reports through, and the run of tests/go/drift its two suites
# share. Different suites, different processes - GLOSSARY: HI.34 says a suite
# sources test_lib.sh and nothing else, so a helper more than one of them
# needs lives here instead of being copied.
#
# Part of the tests/test_lib.sh harness; sourced by it, never on its own.
# shellcheck disable=SC2329

# _hi_lint_find <find-name-expr...> - the files a lint sweeps. The exclusions
# live here, not at each caller: packaging/mkpkg.sh stages a *copy* of the tree
# under dist/, so a run after a local package build would lint everything twice
# and report against paths that are not the source. .claude/ is agent config
# and local scratch; tests/scratch/ is one-off measuring and driving scripts, kept
# to run again and held to no gate; node_modules/ is `npm ci --prefix
# .github`'s install. tests/go/drift/tree.go's swept is the same list.
function _hi_lint_find() {
  find "$_HI_ROOT" \( "$@" \) -not -path '*/.git/*' -not -path '*/node_modules/*' \
    -not -path "$_HI_ROOT/dist/*" -not -path "$_HI_ROOT/.claude/*" -not -path "$_HI_ROOT/tests/scratch/*" \
    -not -path "$_HI_ROOT/coverage-report/*" -not -path "$_HI_ROOT/coverage-v2-report/*" | sort
}

# The counted-file suite protocol - the lint twin of report.sh's
# _hi_suite_begin/_hi_suite_end, reporting files where those report cases.
# A lint suite opens with _hi_lint_suite_begin, runs its halves, and closes
# with _hi_lint_suite_end. The counts line the end helper prints is parsed by
# test_runner.sh's collector, so its format moves only in lockstep with
# _hi_report_counts' readers.

# _hi_lint_has <tool> - true, or a yellow "not installed" skip
function _hi_lint_has() {
  command -v "$1" >/dev/null 2>&1 && return 0
  _hi_skip "$1" "not installed"
  return 1
}

# _hi_lint_fail <left> <label> [text] [verdict] - one red verdict row (FAILED
# unless named), <text> indented under it, and <label> named to the runner's
# recap; the caller bumps its own counter.
function _hi_lint_fail() {
  _hi_align "$1" "${4:-FAILED}" "$RED"
  [ -z "${3:-}" ] || printf '%s\n' "$3" | sed 's/^/      /'
  _hi_note_failure "$2"
}

# _hi_lint_cmd <ok-left> <fail-left> <label> <cmd...> - one counted file: <cmd>,
# run from the root, an OK row, or a red one over what it said.
function _hi_lint_cmd() {
  local ok="$1" fail="$2" label="$3" out
  shift 3
  _HI_LINT_TOTAL=$((_HI_LINT_TOTAL + 1))
  if out="$(cd "$_HI_ROOT" && "$@" 2>&1)"; then
    _hi_align "$ok" "OK" "$GREEN"
  else
    _hi_lint_fail "$fail" "$label" "$out"
    return 1
  fi
}

# _hi_lint_drift <tree|docs> - build tests/go/drift, run that half of its checks
# over the tree, and print its records (tests/go/drift/report.go has the
# format) as rows. The counts go straight into the suite's, since a return
# status wraps at 256; a run that ends with no end record is a failure.
# GOTOOLCHAIN=local: the go on PATH, never one fetched for this.
function _hi_lint_drift() {
  local bin="$_HI_WORKDIR/drift" rows="$_HI_WORKDIR/drift.rows" said="" kind a b c ended=""
  _hi_lint_has go || return 0
  if ! said="$(GOTOOLCHAIN=local go -C "$_HI_ROOT/tests/go" build -buildvcs=false -o "$bin" ./drift 2>&1)"; then
    _HI_LINT_TOTAL=$((_HI_LINT_TOTAL + 1))
    _hi_lint_fail " | tests/go/drift does not build" "drift: go build failed" "$said"
    return 1
  fi
  said="$("$bin" "$_HI_ROOT" "$1" 2>&1 >"$rows")" || true
  while IFS=$'\t' read -r kind a b c; do
    case "$kind" in
    head) _hi_h2 "$a" ;;
    ok) _hi_align " | $a" "OK" "$GREEN" ;;
    skip) _hi_skip "$a" "$b" ;;
    fail) _hi_lint_fail " | $c" "$b" "" "$a" ;;
    text) printf '      %s\n' "$a" ;;
    end) _HI_LINT_TOTAL=$((_HI_LINT_TOTAL + a)) _HI_LINT_FAILED=$((_HI_LINT_FAILED + b)) ended=1 ;;
    esac
  done <"$rows"
  [ -z "$ended" ] || return 0
  _HI_LINT_TOTAL=$((_HI_LINT_TOTAL + 1))
  _hi_lint_fail " | tests/go/drift stopped before its last check" "drift: ${said:-it ended with no word why}" "$said"
  return 1
}

# _hi_lint_suite_begin <banner> - zero the file counters, start the clock,
# print the suite heading.
function _hi_lint_suite_begin() {
  _HI_LINT_TOTAL=0
  _HI_LINT_FAILED=0
  _HI_SKIPPED=0
  _HI_T0="$(_hi_now)"
  _hi_h1 "$1"
}

# _hi_lint_halves <fn...> - run each lint half, folding its return value into
# $_HI_LINT_FAILED.
function _hi_lint_halves() {
  local _hi_lint_half
  for _hi_lint_half in "$@"; do
    "$_hi_lint_half" || _HI_LINT_FAILED=$((_HI_LINT_FAILED + $?))
  done
}

# _hi_lint_suite_end - the counts line plus the closing banner; exits with the
# failed-file count when there is anything to report.
function _hi_lint_suite_end() {
  _hi_report_counts "$_HI_LINT_TOTAL" "$_HI_LINT_FAILED" "$_HI_SKIPPED"

  local skipped=""
  [ "$_HI_SKIPPED" -gt 0 ] && skipped=", $_HI_SKIPPED skipped"
  if [ "$_HI_LINT_FAILED" -eq 0 ]; then
    _hi_h1 "Found no issues ($_HI_LINT_TOTAL files$skipped, $(_hi_elapsed "$_HI_T0" "$(_hi_now)")s)" "$BRGREEN"
  else
    _hi_h1 "Found issues: $_HI_LINT_FAILED/$_HI_LINT_TOTAL files$skipped ($(_hi_elapsed "$_HI_T0" "$(_hi_now)")s)" "$RED"
    exit "$_HI_LINT_FAILED"
  fi
}
