#!/usr/bin/env bash
# Unit tests for the tests/lib/ harness - what a suite counts and what it prints.
# tests/lib/report.sh: the counters, the begin/end banners,
# the skip and failure ledgers test_runner.sh reads back, and the two things
# every line goes through - _hi_align and _hi_dump_log.
#
# The harness is the one code whose bugs would be invisible: a broken _hi_case
# under-counts failures and every suite still looks green.
#
# Anything that exits or installs a trap runs in a subshell so it can't take
# this suite down.
#
# GLOSSARY: HI.30 + HI.34.
# shellcheck disable=SC2329
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

# runs "$@" with the counters sandboxed, so a case can call _hi_case/
# _hi_suite_begin freely without corrupting this suite's own tally, or the
# runner's live one in $_HI_PROGRESS_FILE
function _hi_sandboxed() {
  local saved_total="$_HI_TOTAL" saved_failed="$_HI_FAILED" rc=0 _HI_PROGRESS_FILE=""
  "$@" || rc=$?
  _HI_TOTAL="$saved_total"
  _HI_FAILED="$saved_failed"
  return "$rc"
}

function test_case_counts_a_pass() {
  _hi_suite_begin
  _hi_case _hi_true
  [ "$_HI_TOTAL" -eq 1 ] && [ "$_HI_FAILED" -eq 0 ] || _hi_why _HI_TOTAL _HI_FAILED
}

function test_case_counts_a_failure() {
  _hi_suite_begin
  _hi_case _hi_false
  [ "$_HI_TOTAL" -eq 1 ] && [ "$_HI_FAILED" -eq 1 ] || _hi_why _HI_TOTAL _HI_FAILED
}

function test_case_keeps_running_after_a_failure() {
  _hi_suite_begin
  _hi_case _hi_false
  _hi_case _hi_true
  _hi_case _hi_false
  [ "$_HI_TOTAL" -eq 3 ] && [ "$_HI_FAILED" -eq 2 ] || _hi_why _HI_TOTAL _HI_FAILED
}

function test_assert_passes_through_arguments() {
  local out
  out="$(_hi_strip_ansi "$(_hi_assert "with args" test 1 -eq 1)")"
  printf '%s\n' "$out" | grep -E 'with args +OK$' >/dev/null || _hi_why out
}

function test_assert_reports_ok_and_returns_zero() {
  local out
  out="$(_hi_strip_ansi "$(_hi_assert "some label" _hi_true)")"
  printf '%s\n' "$out" | grep -E 'some label +OK$' >/dev/null || _hi_why out
}

# ...and says where: a failed case is run once more under `set -x`, the
# trace's tail on stderr - the comparison that failed, with its values - so a
# case with no word of its own still names its cause. One rerun only: a case
# that passes it is FLAKY, returns 0 (not a failure), and is noted beside the
# failures file for the runner's recap; one that fails it too stays FAILED.
function _hi_rr_fails() {
  local got=2
  [ "$got" = 3 ]
}
# its flag is the calling case's, $_HI_RR_FLAG: each try of the case it is
# runs in a directory of its own, where a flag would never be seen again
function _hi_rr_flake() {
  [ -f "$_HI_RR_FLAG" ] && return 0
  : >"$_HI_RR_FLAG"
  return 1
}
# Run in a subshell with the rerun forced on, xtrace off, and BASH_XTRACEFD
# unset: the coverage sweeps turn the rerun off (_HI_TRACE_RERUN=0), trace
# every line (bashcov), and point xtrace at their tracer's own fd - where the
# trace this case reads would never arrive, and its own lines would.
function test_a_failed_case_reruns_with_a_trace() {
  (
    set +x
    unset BASH_XTRACEFD
    export _HI_TRACE_RERUN=1
    _hi_rr_check
  ) || _hi_why
}
function _hi_rr_check() {
  local err out fails="$_HI_WORKDIR/rr.fails" _HI_RR_FLAG="$_HI_WORKDIR/rr.flag"
  err="$(_HI_FAILS_FILE="$fails" _hi_assert "rr" _hi_rr_fails 2>&1 >/dev/null)" && return 1
  [[ "$err" == *"traced rerun (exit 1)"* && "$err" == *"'[' 2 = 3 ']'"* ]] || {
    printf 'rerun said: [%s]\n' "$err" >&2
    return 1
  }
  rm -f "$_HI_RR_FLAG" "$fails.flaky"
  out="$(_HI_FLAKY_OK=1 _HI_FAILS_FILE="$fails" _hi_assert "rr-flake" _hi_rr_flake 2>/dev/null)" || return 1
  if ! [[ "$(_hi_strip_ansi "$out")" == *"rr-flake"*"FLAKY"* ]] || ! grep -qx 'rr-flake' "$fails.flaky"; then
    printf 'a flake reported: [%s]\n' "$out" >&2
    return 1
  fi
  # ...and on native Linux x64 a flake is a failure all the same
  rm -f "$_HI_RR_FLAG" "$fails"
  _HI_FLAKY_OK=0 _HI_FAILS_FILE="$fails" _hi_assert "rr-strict" _hi_rr_flake >/dev/null 2>&1 && return 1
  grep -qF 'rr-strict (flaky' "$fails" || return 1
  err="$(_HI_TRACE_RERUN=0 _hi_assert "rr" _hi_rr_fails 2>&1 >/dev/null)" && return 1
  [[ "$err" != *"rerun"* ]] || return 1
  # the trace stays out of a case's own `2>&1` capture, so a case that counts
  # its stderr lines still passes the rerun and reads FLAKY (bash 4.1+)
  [ "${BASH_VERSINFO[0]}${BASH_VERSINFO[1]}" -ge 41 ] || return 0
  rm -f "$_HI_RR_FLAG" "$fails.flaky"
  out="$(_HI_FLAKY_OK=1 _HI_FAILS_FILE="$fails" _hi_assert "rr-stderr" _hi_rr_stderr_flake 2>/dev/null)" || return 1
  [[ "$(_hi_strip_ansi "$out")" == *"rr-stderr"*"FLAKY"* ]]
}
function _hi_rr_stderr_flake() {
  local out
  out="$({ printf 'one\n' >&2; } 2>&1)"
  [ -f "$_HI_RR_FLAG" ] && [ "$(printf '%s\n' "$out" | wc -l)" -eq 1 ] && return 0
  : >"$_HI_RR_FLAG"
  return 1
}

# Each try of a case runs in a new, empty $_HI_WORKDIR under the suite's,
# and the caller's is back after: a first try that wrote there and failed
# leaves its rerun nothing to trip on, which is what lets the flake pass
function _hi_rr_fresh() {
  local left
  left="$(ls -A "$_HI_WORKDIR")"
  [ -z "$left" ] && [ "${_HI_WORKDIR%/case.*}" = "$_HI_SUITE_WORKDIR" ] || return 2
  printf '%s\n' "$_HI_WORKDIR" >>"$_HI_RR_SEEN"
  : >"$_HI_WORKDIR/left"
  [ -f "$_HI_RR_FLAG" ] && return 0
  : >"$_HI_RR_FLAG"
  return 1
}
# Forced on as test_a_failed_case_reruns_with_a_trace is: under a coverage
# sweep there would be no second try to count.
function test_each_try_of_a_case_gets_an_empty_workdir() {
  (
    set +x
    unset BASH_XTRACEFD
    _HI_TRACE_RERUN=1 _hi_rr_fresh_check
  ) || _hi_why
}
function _hi_rr_fresh_check() {
  local out tries mine="$_HI_WORKDIR" _HI_RR_FLAG="$_HI_WORKDIR/rr.flag" _HI_RR_SEEN="$_HI_WORKDIR/rr.seen"
  out="$(_HI_FLAKY_OK=1 _HI_FAILS_FILE="$_HI_WORKDIR/rr.fails" _hi_assert "rr-fresh" _hi_rr_fresh 2>&1)" ||
    _hi_why out || return 1
  tries="$(sort -u "$_HI_RR_SEEN" | wc -l)"
  out="$(_hi_strip_ansi "$out")"
  [ "$tries" -eq 2 ] && [[ "$out" == *"rr-fresh"*"FLAKY"* ]] || _hi_why tries out || return 1
  [ "$_HI_WORKDIR" = "$mine" ] || _hi_why mine _HI_WORKDIR
}

# _HI_RERUN_CHECK=1 runs a passing case once more: one whose first try
# changed what lies outside its directory is FAILED and noted, one that
# holds is OK
function _hi_rr_once() {
  [ ! -e "$_HI_RR_FLAG" ] || return 1
  : >"$_HI_RR_FLAG"
}
function test_rerun_check_fails_a_case_its_leftovers_break() {
  local out fails="$_HI_WORKDIR/rr-check.fails" _HI_RR_FLAG="$_HI_WORKDIR/rr.once"
  _HI_RERUN_CHECK=0 _hi_assert "rr-once" _hi_rr_once >/dev/null 2>&1 || _hi_because "off, a first try failed" || return 1
  rm -f "$_HI_RR_FLAG"
  ! out="$(_HI_RERUN_CHECK=1 _HI_FAILS_FILE="$fails" _hi_assert "rr-once" _hi_rr_once 2>&1)" ||
    _hi_because "a case its leftovers break passed: $out" || return 1
  out="$(_hi_strip_ansi "$out")"
  [[ "$out" == *"rr-once"*"FAILED"*"failed a second run"* ]] && grep -qxF 'rr-once (fails a second run)' "$fails" ||
    _hi_why out fails || return 1
  _HI_RERUN_CHECK=1 _hi_assert "rr-holds" _hi_true >/dev/null 2>&1 || _hi_because "a case that holds failed"
}

# A failure that took over 30s is traced too, apart from the suite's shell: a
# second failure with its trace, a pass that is a failure all the same, and a
# rerun that hangs ended with the trace it got to
function _hi_rr_hangs() {
  local where=here
  [ "$where" = here ] && sleep 30
}
function test_a_slow_failure_is_traced_and_a_hung_rerun_is_ended() {
  (
    set +x
    unset BASH_XTRACEFD
    _HI_TRACE_RERUN=1 _hi_rr_slow_check
  ) || _hi_why
}
function _hi_rr_slow_check() {
  local _HI_RR_FLAG="$_HI_WORKDIR/rr.flag"
  _hi_trace_rerun 31 _hi_rr_fails && return 1
  [[ "$_HI_RERUN_OUT" == *"traced rerun (exit 1, the failure took 31s)"* && "$_HI_RERUN_OUT" == *"'[' 2 = 3 ']'"* ]] ||
    _hi_because "a slow failure said: [$_HI_RERUN_OUT]" || return 1
  rm -f "$_HI_RR_FLAG"
  _hi_rr_flake || :
  ! _hi_trace_rerun 31 _hi_rr_flake || _hi_because "a slow failure passed as a flake" || return 1
  [[ "$_HI_RERUN_OUT" == *"traced rerun passed in "*"where the failure took 31s"*"never a flake"* ]] ||
    _hi_because "a slow failure whose rerun passed said: [$_HI_RERUN_OUT]" || return 1
  # a limit of a second: the time it took, and half a minute
  _hi_trace_rerun_slow -29 _hi_rr_hangs && return 1
  [[ "$_HI_RERUN_OUT" == *"ended at 1s"*"where it stood"* && "$_HI_RERUN_OUT" == *"sleep 30"* ]] ||
    _hi_because "a hung rerun said: [$_HI_RERUN_OUT]" || return 1
  [ ! -e "$_HI_WORKDIR/hi.rerun.$$" ] || _hi_because "the trace file was left behind"
}

# An assertion with no words of its own names itself: the statement, off the
# suite's file at the caller's line, every line of it, and each variable it
# was handed, a long one cut and an unset one said to be
function _hi_why_fixture() {
  local got=two long
  printf -v long '%400s' ''
  [ "$got" = three ] &&
    [ -n "$long" ] || _hi_why got long nosuchvar 'not a name'
}
function test_why_names_the_statement_and_its_values() {
  local err rc=0
  err="$(_hi_why_fixture 2>&1)" || rc=$?
  [ "$rc" = 1 ] || _hi_because "it returned $rc" || return 1
  [[ "$err" == *"not so, at "*".sh:"*": [ \"\$got\" = three ] && [ -n \"\$long\" ] || _hi_why got long nosuchvar"* ]] ||
    _hi_because "the statement: [$err]" || return 1
  [[ "$err" == *"got=[two]"* && "$err" == *"(400 characters, cut)"* && "$err" == *"nosuchvar=[<unset>]"* && "$err" != *"not a name="* ]] ||
    _hi_because "the values: [$err]"
}

# The end of a transcript under a failure line, without the escapes a prompt
# wrote; one that is empty or missing is said to be
function test_show_transcript_prints_the_tail_as_text() {
  local got
  local f="$_HI_WORKDIR/shown.out" out
  printf 'first\n\033[2J\033[1;32mgreen\033[0m words\r\n\033]0;title\alast\n' >"$f"
  out="$(_hi_show_transcript "the transcript" "$f" 2)"
  got="$(printf '      the transcript, its last 2 lines:\n        green words\n        last')"
  [ "$out" = "$got" ] ||
    _hi_because "shown: [$out]" || return 1
  out="$(_hi_show_transcript "the transcript" "$f.none")"
  [[ "$out" == *"the transcript: nothing was written ($f.none)"* ]] || _hi_because "a missing one: [$out]"
}

# A case that took a second or more is noted with its label beside the
# failures file, for the runner's slowest cases; a quicker one is not, and
# nothing is outside a run. The case moves $SECONDS on where a sleep would
# wait, in a subshell, so this one is not itself noted as slow.
function test_case_notes_the_time_a_slow_case_took() {
  local got
  local fails="$_HI_WORKDIR/times.fails"
  rm -f "$fails.times"
  (_hi_times_run "$fails")
  got="$(wc -l <"$fails.times")"
  [ "$got" -eq 2 ] || _hi_because "noted: $(cat "$fails.times" 2>&1)" || return 1
  { grep -qE "^[34]$(printf '\t')a slow one\$" "$fails.times" &&
    grep -qE "^[23]$(printf '\t')_hi_takes 2\$" "$fails.times"; } || _hi_why fails
}
function _hi_times_run() {
  local _HI_TOTAL=0 _HI_FAILED=0 _HI_PROGRESS_FILE=""
  _hi_note_time 3 "outside a run"
  local _HI_FAILS_FILE="$1"
  _hi_note_time 0 "a quick one"
  _hi_case _hi_assert "a slow one" _hi_takes 3 >/dev/null
  _hi_case _hi_takes 2
}
function _hi_takes() { SECONDS=$((SECONDS + $1)); }

# _hi_run_said: a run's words and exit status come through as they are, and a
# run that said anything - wrong words, a non-zero exit - is never made twice.
# Only one that wrote nothing is, once, where a flake may pass, and it is
# listed as flaky. Silent to the end, or where no flake may pass, it stays
# silent and is named on stderr: the caller's assertion fails as before.
# _hi_said_prog <silent-runs> <exit> - says "run <n>" unless <n> is listed
function _hi_said_prog() {
  local n=0
  [ ! -f "$_HI_WORKDIR/said.n" ] || read -r n <"$_HI_WORKDIR/said.n"
  n=$((n + 1))
  printf '%s\n' "$n" >"$_HI_WORKDIR/said.n"
  case " $1 " in *" $n "*) ;; *) printf 'run %s\n' "$n" ;; esac
  return "$2"
}
# _hi_said_try <flaky-ok> <silent-runs> <exit> - "<words>|<exit>|<runs>|<flaky notes>"
function _hi_said_try() {
  local out rc=0 n=0 flaky=0 fails="$_HI_WORKDIR/said.fails"
  rm -f "$_HI_WORKDIR/said.n" "$fails.flaky"
  out="$(_HI_FLAKY_OK="$1" _HI_FAILS_FILE="$fails" _hi_run_said "the prog" _hi_said_prog "$2" "$3" 2>"$_HI_WORKDIR/said.err")" || rc=$?
  read -r n <"$_HI_WORKDIR/said.n"
  [ ! -f "$fails.flaky" ] || flaky="$(grep -c 'the prog wrote nothing' "$fails.flaky" || true)"
  printf '%s|%s|%s|%s' "$out" "$rc" "$n" "$flaky"
}
function _hi_said_is() {
  local want="$1" got
  shift
  got="$(_hi_said_try "$@")"
  [ "$got" = "$want" ] || _hi_because "_hi_said_try $*: want [$want], got [$got]"
}
function test_run_said_passes_a_run_through() {
  _hi_said_is "run 1|0|1|0" 1 "" 0 || _hi_why || return 1
  _hi_said_is "run 1|3|1|0" 1 "" 3 || _hi_why || return 1
  [ ! -s "$_HI_WORKDIR/said.err" ] || _hi_why
}
function test_run_said_reruns_only_a_silent_run() {
  _hi_said_is "run 2|0|2|1" 1 "1" 0 || _hi_why || return 1
  [ ! -s "$_HI_WORKDIR/said.err" ] || _hi_why
}
function test_run_said_leaves_a_silent_run_failing() {
  _hi_said_is "|0|2|1" 1 "1 2" 0 || _hi_why || return 1
  grep -qF 'the prog wrote nothing and exited 0' "$_HI_WORKDIR/said.err" || _hi_why || return 1
  _hi_said_is "|4|2|1" 1 "1 2" 4 || _hi_why || return 1
  _hi_said_is "|0|1|0" 0 "1" 0 || _hi_why || return 1
  grep -qF 'the prog wrote nothing and exited 0' "$_HI_WORKDIR/said.err" || _hi_why
}
function _hi_said_stderr_only() {
  printf 'only stderr\n' >&2
}
function test_run_said_both_counts_stderr_as_said() {
  local out
  out="$(_HI_FLAKY_OK=1 _hi_run_said --both "the prog" _hi_said_stderr_only 2>/dev/null)" || _hi_why || return 1
  [ "$out" = "only stderr" ] || _hi_why out
}

function test_assert_reports_failed_and_returns_nonzero() {
  local out rc=0
  # the capture stays on _hi_assert itself: wrapping it in _hi_strip_ansi would
  # report the stripper's exit status, which is 0 whatever _hi_assert returned
  out="$(_hi_assert "some label" _hi_false)" || rc=$?
  { [ "$rc" -ne 0 ] && printf '%s\n' "$(_hi_strip_ansi "$out")" | grep -E 'some label +FAILED$' >/dev/null; } || _hi_why rc out
}

function test_check_counts_and_labels_in_one_call() {
  _hi_suite_begin
  _hi_check "a failing check" _hi_false >/dev/null
  [ "$_HI_TOTAL" -eq 1 ] && [ "$_HI_FAILED" -eq 1 ] || _hi_why _HI_TOTAL _HI_FAILED
}

function test_suite_begin_zeroes_both_counters() {
  _HI_TOTAL=7
  _HI_FAILED=3
  _hi_suite_begin
  [ "$_HI_TOTAL" -eq 0 ] && [ "$_HI_FAILED" -eq 0 ] || _hi_why _HI_TOTAL _HI_FAILED
}

# _hi_ended <total> <failed> <arg...> - _hi_suite_end at those counts, in a
# subshell as it exits
function _hi_ended() {
  (
    _HI_TOTAL="$1"
    _HI_FAILED="$2"
    shift 2
    _hi_suite_end "$@"
  )
}

function test_suite_end_exits_zero_when_nothing_failed() {
  _hi_ended 4 0 thing >/dev/null || _hi_why
}

function test_suite_end_exits_with_the_failure_count() {
  local rc=0
  _hi_ended 5 3 thing >/dev/null || rc=$?
  [ "$rc" -eq 3 ] || _hi_why rc
}

function test_suite_end_default_wording_uses_the_subject() {
  local out
  out="$(_hi_ended 2 0 "check.sh")"
  [[ "$out" == *"All check.sh checks passed (2 cases)"* ]] || _hi_why out
}

function test_suite_end_default_failure_wording_shows_the_ratio() {
  local out
  out="$(_hi_ended 5 2 "check.sh")" || true
  [[ "$out" == *"2/5 check.sh checks FAILED"* ]] || _hi_why out
}

function test_suite_end_honours_custom_banners() {
  local pass fail
  pass="$(_hi_ended 1 0 "" "custom pass line" "custom fail line")"
  fail="$(_hi_ended 1 1 "" "custom pass line" "custom fail line")" || true
  [[ "$pass" == *"custom pass line"* && "$fail" == *"custom fail line"* ]] || _hi_why pass fail
}

function test_report_counts_writes_total_and_failed() {
  local file="$_HI_WORKDIR/counts.reported"
  _HI_COUNTS_FILE="$file" _hi_report_counts 9 2
  _hi_file_is "$file" "9 2 0" || _hi_why file
}

function test_report_counts_writes_the_skip_tally() {
  local file="$_HI_WORKDIR/counts.skiptally"
  _HI_COUNTS_FILE="$file" _hi_report_counts 9 2 3
  _hi_file_is "$file" "9 2 3" || _hi_why file
}

function test_case_keeps_the_progress_file_current() {
  local file="$_HI_WORKDIR/progress.live"
  (
    _HI_PROGRESS_FILE="$file" _HI_TOTAL=0 _HI_FAILED=0 _HI_SKIPPED=1
    _hi_case _hi_true
    _hi_case _hi_false
  )
  _hi_file_is "$file" "2 1 1" || _hi_why file
}

function test_case_names_itself_before_it_runs() {
  local file="$_HI_WORKDIR/progress.named" seen want
  seen="$(
    _HI_PROGRESS_FILE="$file" _HI_TOTAL=0 _HI_FAILED=0
    _hi_case cat "$file.case"
  )"
  # a label is cut to a line's worth, and a temp path may be longer
  want="cat $file.case"
  [ "$seen" = "${want:0:100}" ] || _hi_why seen want
}

function test_note_failure_appends_the_label() {
  local file
  file="$_HI_WORKDIR/fails.noted"
  # a rerun starts where the first try did: nothing noted
  rm -f "$file"
  (
    _HI_FAILS_FILE="$file"
    _hi_note_failure "first case"
    _hi_note_failure "second case"
  )
  _hi_file_is "$file" "first case\nsecond case" || _hi_why file
}

function test_note_failure_is_a_noop_without_a_fails_file() {
  (
    unset _HI_FAILS_FILE
    _hi_note_failure "nobody listening"
  ) || _hi_why
}

# run standalone (no runner above it) the helper must do nothing at all,
# rather than erroring on an unset path
function test_report_counts_is_a_noop_without_a_counts_file() {
  (
    unset _HI_COUNTS_FILE
    _hi_report_counts 1 0
  ) || _hi_why
}

function test_report_skip_marks_the_suite_as_skipped() {
  local file
  file="$_HI_WORKDIR/counts.skipped"
  (
    _HI_COUNTS_FILE="$file"
    _hi_report_skip "no docker"
  )
  _hi_file_is "$file" "SKIP no docker" || _hi_why file
}

function test_report_skip_is_a_noop_without_a_counts_file() {
  (
    unset _HI_COUNTS_FILE
    _hi_report_skip "no docker"
  ) || _hi_why
}

# _hi_require_bin's skip path has to reach the runner, or a suite that never ran
# a case still renders as a green PASS - the whole point of the status
function test_require_reports_a_skip_for_a_missing_binary() {
  local file got
  file="$_HI_WORKDIR/counts.require"
  (
    _HI_COUNTS_FILE="$file"
    _hi_require_bin definitely-not-a-real-binary >/dev/null 2>&1
  ) || true
  got="$(cat "$file")"
  [[ "$got" == SKIP* ]] || _hi_why got file
}

# the counter has to be bumped in the *caller's* shell, so the output goes to
# a file rather than through $(...) - a command substitution would run
# _hi_skip in a subshell and lose the increment it is meant to prove
function test_skip_counts_the_case_without_passing_it() {
  local out file="$_HI_WORKDIR/skip.out"
  local _HI_SKIPPED=0 _HI_REQUIRE_RUN=0
  _hi_skip "[case]" "no python3" >"$file"
  out="$(cat "$file")"
  [ "$_HI_SKIPPED" -eq 1 ] && [[ "$out" == *SKIPPED* ]] && [[ "$out" == *"no python3"* ]] || _hi_why out _HI_SKIPPED
}

# $_HI_REQUIRE_RUN is pinned off in every case below that skips something: the
# runner hands it down to each suite, so a `--require-run` run of this suite
# would otherwise put its own cases under the rule they are describing.
function test_suite_end_names_the_skipped_cases() {
  local out
  out="$(
    _HI_REQUIRE_RUN=0
    _HI_TOTAL=3
    _HI_FAILED=0
    _HI_SKIPPED=2
    _hi_suite_end demo
  )" || true
  [[ "$out" == *"3 cases, 2 skipped"* ]] || _hi_why out
}

# --require-run: a case that never ran is a failure, and the suite has to exit
# non-zero saying so - a green suite with a yellow line in it is the hole the
# flag exists to close
function test_suite_end_fails_on_a_skip_under_require_run() {
  local out rc=0
  out="$(
    _HI_REQUIRE_RUN=1
    _HI_TOTAL=3
    _HI_FAILED=0
    _HI_SKIPPED=2
    _hi_suite_end demo
  )" || rc=$?
  [ "$rc" -eq 2 ] && [[ "$out" == *"stood down"* ]] && [[ "$out" == *"--require-run"* ]] || _hi_why rc out
}

# a suite that both failed and skipped keeps its own failure wording, with the
# stand-downs added to the count rather than replacing what broke
function test_suite_end_adds_skips_to_real_failures() {
  local out rc=0
  out="$(
    _HI_REQUIRE_RUN=1
    _HI_TOTAL=5
    _HI_FAILED=2
    _HI_SKIPPED=1
    _hi_suite_end demo
  )" || rc=$?
  [ "$rc" -eq 3 ] && [[ "$out" == *"2/5 demo checks FAILED"* ]] && [[ "$out" == *"1 more stood down"* ]] || _hi_why rc out
}

# ...but the tally it hands the runner is unchanged: the cases skipped, they
# did not fail an assertion, and the summary's two columns have to keep saying
# which is which
function test_require_run_leaves_the_counts_alone() {
  local file
  file="$_HI_WORKDIR/counts.require_run"
  (
    _HI_REQUIRE_RUN=1
    _HI_COUNTS_FILE="$file"
    _HI_TOTAL=4
    _HI_FAILED=1
    _HI_SKIPPED=2
    _hi_suite_end thing >/dev/null
  ) || true
  _hi_file_is "$file" "4 1 2" || _hi_why file
}

# the label and the reason are only in hand inside _hi_skip, so that is where
# the runner's recap has to be told which case went missing
function test_skip_names_the_case_under_require_run() {
  local file fails got got2
  file="$_HI_WORKDIR/skip.requirerun.out"
  fails="$_HI_WORKDIR/skip.requirerun.fails"
  : >"$fails"
  (
    _HI_REQUIRE_RUN=1
    _HI_FAILS_FILE="$fails"
    _HI_SKIPPED=0
    _hi_skip "[mise]" "image did not build" >"$file"
  )
  got="$(cat "$fails")"
  got2="$(cat "$file")"
  [[ "$got" == *"[mise]"* ]] && [[ "$got" == *"image did not build"* ]] && [[ "$got2" == *SKIPPED* ]] || _hi_why got got2 fails file
}

function test_suite_end_stays_quiet_with_nothing_skipped() {
  local out
  out="$(
    _HI_TOTAL=3
    _HI_FAILED=0
    _HI_SKIPPED=0
    _hi_suite_end demo
  )" || true
  [[ "$out" == *"3 cases)"* ]] && [[ "$out" != *skipped* ]] || _hi_why out
}

function test_suite_end_reports_its_counts() {
  local file
  file="$_HI_WORKDIR/counts.suite_end"
  (
    _HI_COUNTS_FILE="$file"
    _HI_TOTAL=5
    _HI_FAILED=2
    _HI_SKIPPED=1
    _hi_suite_end thing >/dev/null
  ) || true
  _hi_file_is "$file" "5 2 1" || _hi_why file
}

# _hi_dump_log prints a log's text, never its *path*: every log is under
# $_HI_WORKDIR, deleted by _hi_test_cleanup's rm -rf before anyone could
# follow a path, so the transcript holds the only surviving copy.
function _hi_dump_log_out() {
  _hi_strip_ansi "$(_hi_dump_log "$@")"
}

function test_dump_log_prints_the_logs_text() {
  local log="$_HI_WORKDIR/dump.log" out
  printf 'first line\nsecond line\n' >"$log"
  out="$(_hi_dump_log_out "it broke:" "$log")"
  [[ "$out" == *"first line"* ]] && [[ "$out" == *"second line"* ]] || _hi_why out
}

function test_dump_log_indents_the_text_it_dumps() {
  local log="$_HI_WORKDIR/dump.log" out
  printf 'a failure\n' >"$log"
  out="$(_hi_dump_log_out "it broke:" "$log")"
  # six spaces, the indent _hi_case_result already dumps transcripts at
  printf '%s\n' "$out" | grep -x '      a failure' >/dev/null || _hi_why out
}

function test_dump_log_prints_its_message() {
  local log="$_HI_WORKDIR/dump.log" out
  printf 'noise\n' >"$log"
  out="$(_hi_dump_log_out "the pod never started:" "$log")"
  [[ "$out" == *"the pod never started:"* ]] || _hi_why out
}

function test_dump_log_says_so_when_the_log_is_empty() {
  local log="$_HI_WORKDIR/empty.log" out
  : >"$log"
  out="$(_hi_dump_log_out "it broke:" "$log")"
  [[ "$out" == *"it broke:"* ]] && [[ "$out" == *"wrote nothing"* ]] || _hi_why out
}

# a command can fail before its redirection ever creates the file
function test_dump_log_survives_a_missing_log() {
  local out
  out="$(_hi_dump_log_out "it broke:" "$_HI_WORKDIR/never-written.log")"
  [[ "$out" == *"it broke:"* ]] && [[ "$out" == *"wrote nothing"* ]] || _hi_why out
}

# the path is not printed: it is unlinked before it can be read, so printing
# it would be pointing at nothing
function test_dump_log_does_not_print_the_path() {
  local log="$_HI_WORKDIR/dump.log" out
  printf 'boom\n' >"$log"
  out="$(_hi_dump_log_out "it broke:" "$log")"
  [[ "$out" != *"$log"* ]] || _hi_why out log
}
# _hi_align is the one rule behind every verdict a run prints - the per-case
# lines here and the per-suite ones the runner leaves
# behind. runner_test.sh covers it from that end; these cover it directly.
function _hi_align_out() {
  _hi_strip_ansi "$(_hi_align "$@")"
}

function test_align_spans_hi_max_width() {
  local out
  export _HI_MAX_WIDTH=60
  out="$(_hi_align_out " | a label" "OK")"
  unset _HI_MAX_WIDTH
  [ "${#out}" -eq 60 ] || _hi_why out
}

# the point of it: two labels of different lengths put their verdict in the
# same column rather than each ragging along behind its own label
function test_align_puts_verdicts_in_one_column() {
  local short long
  export _HI_MAX_WIDTH=60
  short="$(_hi_align_out " | a" "OK")"
  long="$(_hi_align_out " | a much longer label" "OK")"
  unset _HI_MAX_WIDTH
  # the column each verdict starts in, as the width of everything before it
  short="${short%%OK*}"
  long="${long%%OK*}"
  [ "${#short}" -eq "${#long}" ] || _hi_why short long
}

function test_align_defaults_to_eighty_columns() {
  local out
  out="$(_hi_align_out " | a label" "OK")"
  [ "${#out}" -eq 80 ] || _hi_why out
}

# a label with no room left for its verdict overflows rather than truncating,
# and keeps the two-space gutter so the two never run together
function test_align_overflows_rather_than_truncating() {
  local out
  export _HI_MAX_WIDTH=12
  out="$(_hi_align_out " | a label far wider than the width" "OK")"
  unset _HI_MAX_WIDTH
  [[ "$out" == *"a label far wider than the width"* ]] &&
    [[ "$out" == *"  OK" ]] || _hi_why out
}

function test_align_keeps_the_whole_verdict_together() {
  local out
  export _HI_MAX_WIDTH=60
  out="$(_hi_align_out " | a case" "SKIPPED (no python3)")"
  unset _HI_MAX_WIDTH
  [[ "$out" == *"SKIPPED (no python3)" ]] || _hi_why out
}

# a subject that does not exist prints nothing and exits 127: no reporter takes
# that for an empty answer
function test_reporters_refuse_a_missing_subject() {
  ! _hi_prints "" hi_no_such_subject 2>/dev/null || _hi_because "_hi_prints passed" || return 1
  ! _hi_says "" hi_no_such_subject 2>/dev/null || _hi_because "_hi_says passed" || return 1
  ! _hi_var_is "" hi_no_such_subject 2>/dev/null || _hi_because "_hi_var_is passed" || return 1
  ! (_HI_FAILS_FILE="" _hi_expect_eq label "" hi_no_such_subject) >/dev/null 2>&1 || _hi_because "_hi_expect_eq passed"
}

function run_lib_report_tests() {
  _hi_workdir libreporttest

  _hi_suite_begin

  _hi_h1 "Testing tests/lib/: counting and reporting"

  _hi_h2 "Testing: _hi_case / _hi_assert / _hi_check"
  _hi_check "Counts a passing case" _hi_sandboxed test_case_counts_a_pass
  _hi_check "Counts a failing case" _hi_sandboxed test_case_counts_a_failure
  _hi_check "Keeps running after a failure" _hi_sandboxed test_case_keeps_running_after_a_failure
  _hi_check "Assert reports OK" test_assert_reports_ok_and_returns_zero
  _hi_check "Assert reports FAILED and returns non-zero" test_assert_reports_failed_and_returns_nonzero
  _hi_check "...reruns it once, traced; a pass there is FLAKY" test_a_failed_case_reruns_with_a_trace
  _hi_check "...in an empty directory each try, the caller's back after" test_each_try_of_a_case_gets_an_empty_workdir
  _hi_check "_HI_RERUN_CHECK=1 fails a case its leftovers break" test_rerun_check_fails_a_case_its_leftovers_break
  _hi_check "A case of a second or more is noted with its time" test_case_notes_the_time_a_slow_case_took
  _hi_check "Run_said passes words and exit status through" test_run_said_passes_a_run_through
  _hi_check "...reruns only a run that wrote nothing, as a flake" test_run_said_reruns_only_a_silent_run
  _hi_check "...and a run silent to the end still fails" test_run_said_leaves_a_silent_run_failing
  _hi_check "...with --both, stderr counts as said" test_run_said_both_counts_stderr_as_said
  _hi_check "Assert forwards extra arguments" test_assert_passes_through_arguments
  _hi_check "Check counts and labels in one call" _hi_sandboxed test_check_counts_and_labels_in_one_call

  _hi_h2 "Testing: _hi_suite_begin / _hi_suite_end"
  _hi_check "Begin zeroes both counters" _hi_sandboxed test_suite_begin_zeroes_both_counters
  _hi_check "End exits 0 when nothing failed" test_suite_end_exits_zero_when_nothing_failed
  _hi_check "End exits with the failure count" test_suite_end_exits_with_the_failure_count
  _hi_check "End's default pass wording uses the subject" test_suite_end_default_wording_uses_the_subject
  _hi_check "End's default failure wording shows the ratio" test_suite_end_default_failure_wording_shows_the_ratio
  _hi_check "End honours custom banners" test_suite_end_honours_custom_banners

  _hi_h2 "Testing: _hi_report_counts / _hi_note_failure"
  _hi_check "Writes total and failed" test_report_counts_writes_total_and_failed
  _hi_check "Writes the skip tally" test_report_counts_writes_the_skip_tally
  _hi_check "No-op without a counts file" test_report_counts_is_a_noop_without_a_counts_file
  _hi_check "Each case rewrites the progress tally" test_case_keeps_the_progress_file_current
  _hi_check "Each case names itself before it runs" test_case_names_itself_before_it_runs
  _hi_check "A slow failure is traced, and a hung rerun ended" test_a_slow_failure_is_traced_and_a_hung_rerun_is_ended
  _hi_check "A transcript's tail prints as text, or is said to be empty" test_show_transcript_prints_the_tail_as_text
  _hi_check "An assertion with no words names its statement and values" test_why_names_the_statement_and_its_values
  _hi_check "End reports its counts" test_suite_end_reports_its_counts
  _hi_check "Note_failure appends the label" test_note_failure_appends_the_label
  _hi_check "No reporter takes a missing subject for an empty answer" test_reporters_refuse_a_missing_subject
  _hi_check "Note_failure is a no-op standalone" test_note_failure_is_a_noop_without_a_fails_file

  _hi_h2 "Testing: _hi_report_skip / _hi_skip"
  _hi_check "Report_skip marks the suite skipped" test_report_skip_marks_the_suite_as_skipped
  _hi_check "Report_skip is a no-op without a counts file" test_report_skip_is_a_noop_without_a_counts_file
  _hi_check "Require reports a skip for a missing binary" test_require_reports_a_skip_for_a_missing_binary
  _hi_check "Skip counts a case without passing it" test_skip_counts_the_case_without_passing_it
  _hi_check "End names the skipped cases" test_suite_end_names_the_skipped_cases
  _hi_check "End stays quiet with nothing skipped" test_suite_end_stays_quiet_with_nothing_skipped
  _hi_check "End fails on a skip under --require-run" test_suite_end_fails_on_a_skip_under_require_run
  _hi_check "End adds skips to real failures" test_suite_end_adds_skips_to_real_failures
  _hi_check "--require-run leaves the counts alone" test_require_run_leaves_the_counts_alone
  _hi_check "Skip names the case under --require-run" test_skip_names_the_case_under_require_run

  _hi_h2 "Testing: _hi_align"
  _hi_check "Spans _HI_MAX_WIDTH" test_align_spans_hi_max_width
  _hi_check "Verdicts land in one column" test_align_puts_verdicts_in_one_column
  _hi_check "Defaults to 80 columns" test_align_defaults_to_eighty_columns
  _hi_check "A too-wide label overflows, keeping its gutter" test_align_overflows_rather_than_truncating
  _hi_check "A multi-word verdict stays whole" test_align_keeps_the_whole_verdict_together

  _hi_h2 "Testing: _hi_dump_log"
  _hi_check "Dumps the failing log's text" test_dump_log_prints_the_logs_text
  _hi_check "Indents the dump six spaces" test_dump_log_indents_the_text_it_dumps
  _hi_check "Prints the failure message too" test_dump_log_prints_its_message
  _hi_check "Says so when the log is empty" test_dump_log_says_so_when_the_log_is_empty
  _hi_check "Survives a log that was never written" test_dump_log_survives_a_missing_log
  _hi_check "Never prints the (deleted) log path" test_dump_log_does_not_print_the_path
  _hi_suite_end "tests/lib/ (counting and reporting)"
}

run_lib_report_tests
