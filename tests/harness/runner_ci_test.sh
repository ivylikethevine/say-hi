#!/usr/bin/env bash
# The shipped suite table against the workflows that run it: repo text, which
# gives the same answer on every platform, so the ci group runs it once. The
# dev tools beside the runner have their cases here too, each in a tree of its
# own.
# A part of runner_test.sh, a suite of its own so the Windows shards split them.
# The preamble's source line is runner_test.sh's - it sources the harness, and
# holds the helpers the parts share (GLOSSARY: HI.34).
#
# GLOSSARY: HI.30 + HI.34
# SC2031: runner_test.sh sources the runner in a subshell, and the runner
# exports the _HI_ROOT it derives (HI.33); this file reads the harness's
# shellcheck disable=SC2329,SC2031
set -euo pipefail

_HI_RUNNER_PART=ci
# shellcheck source=./runner_test.sh
source "${BASH_SOURCE[0]%/*}/runner_test.sh"

function test_shipped_table_lists_a_group_and_name_per_suite() {
  local group name count=0
  while read -r group name; do
    [ -n "$group" ] && [ -n "$name" ] || _hi_because "malformed --list row: $group $name" || return 1
    count=$((count + 1))
  done < <(_hi_runner_list)
  [ "$count" -gt 0 ] || _hi_because "--list returned nothing"
}

# --list-paths is --list plus the suite's absolute path, for tests/coverage_v2.sh,
# which has to launch each suite script itself. It is a separate flag rather
# than a third column on --list because every --list consumer reads rows with
# `read -r group name` - two of them in this file - where a third field would
# land silently inside $name.
function test_list_paths_adds_a_readable_path_per_suite() {
  local group name path count=0
  while read -r group name path; do
    [ -n "$path" ] && [ -f "$path" ] || _hi_because "--list-paths row has no readable path: $group $name $path" || return 1
    count=$((count + 1))
  done < <(printf '%s\n' "$_HI_LIST_PATHS_OUT")
  [ "$count" -gt 0 ] || _hi_why count
}

# the two listings have to describe the same table, or coverage_v2.sh and CI are
# reading different things
function test_list_paths_matches_list() {
  local got
  got="$(printf '%s\n' "$_HI_LIST_PATHS_OUT" | awk '{print $1, $2}')"
  [ "$got" = "$_HI_LIST_OUT" ] || _hi_why got _HI_LIST_PATHS_OUT _HI_LIST_OUT
}

# Every suite has to be in a group CI actually runs, or it never runs on a push
# and nothing says so. CI invokes groups by name (see ci.yml's `--group fast`/
# `e2e`/`backends`), so this checks the workflow runs every group the table
# uses rather than every suite.
function test_ci_runs_every_group_in_the_table() {
  local workflow="$_HI_ROOT/.github/workflows/ci.yml" group name missing=""
  local -a groups=()
  while read -r group name; do
    _hi_list_has "${groups[*]}" "$group" || groups+=("$group")
  done < <(_hi_runner_list)
  [ "${#groups[@]}" -gt 0 ] || _hi_because "couldn't read the suite table back out of the runner" || return 1
  for group in "${groups[@]}"; do
    # a comma list names several
    grep -qE -- "--group ([a-z]+,)*$group(,[a-z]+)*( |\"|$)" "$workflow" || missing+=" $group"
  done
  [ -z "$missing" ] || _hi_because "groups in the runner but not run by CI:$missing"
}

# bashcov follows only a bash child, and ubuntu's sh is dash, so the
# `#!/bin/sh` files the suites execute as `sh <file>` (common/targets.sh)
# read 0% unless a bash-as-sh sits first on PATH - three points of the
# badge, and nothing else would notice the shim going. The driver shims its
# own PATH (tests/lib/coverage.sh's _hi_cov_shim_sh_to_bash, called before
# it starts sweeping), rather than the CI job building one on PATH by hand
# (not GITHUB_PATH - zizmor's github-env audit rejects that on a
# workflow_run workflow) - so this checks the driver, not the workflow.
function test_coverage_driver_shims_sh_to_bash() {
  local lib="$_HI_ROOT/tests/lib/coverage.sh" out
  # shellcheck disable=SC2016 # the child's script, expanded there
  out="$(env -u _HI_ROOT _HI_HOME="$_HI_HOME" bash -c '
    source "$1" && _hi_cov_shim_sh_to_bash || exit 1
    sh -c "shopt -qo posix && echo bash-posix"
  ' _ "$lib" 2>&1)" || true
  [ "$out" = bash-posix ] || _hi_why out || return 1
  grep -q '_hi_cov_shim_sh_to_bash' "$_HI_ROOT/tests/coverage_v2.sh" ||
    _hi_because "tests/coverage_v2.sh sweeps without shimming sh to bash first"
}

# _hi_cov_resultset <file> <suite> <path> <lines>... - a bashcov resultset of
# one suite, each file's per-line hits as JSON
function _hi_cov_resultset() {
  local file="$1" sep=""
  mkdir -p "${file%/*}"
  printf '{"%s":{"coverage":{' "$2" >"$file"
  shift 2
  while [ "$#" -ge 2 ]; do
    printf '%s"%s":{"lines":%s}' "$sep" "$1" "$2" >>"$file"
    sep=,
    shift 2
  done
  printf '}}}\n' >>"$file"
}

# tests/coverage_v2.sh --merge, over two shards: the suites' hits summed per
# line, the ranking and the figure over the subject alone (no tests/, its
# tests/scratch/ included, no .github/ or .git/, nothing outside the tree), and the union
# written out
function test_coverage_v2_merge_reports_the_subject_alone() {
  local dir="$_HI_WORKDIR/covmerge" root="$_HI_ROOT" out files missed pct rc=0
  _hi_cov_resultset "$dir/shards/a/.resultset.json" one "$root/common/x.sh" '[null,1,0,0]' \
    "$root/tests/t.sh" '[0,0]' /elsewhere/y.sh '[0]'
  _hi_cov_resultset "$dir/shards/b/.resultset.json" two "$root/common/x.sh" '[null,0,2,0]' \
    "$root/tests/scratch/z.sh" '[0,0]' "$root/.github/scripts/q.sh" '[0]' "$root/hi.sh" '[1,null]' \
    "$root/.git/hooks/update.sample" '[0]'
  out="$("$_HI_ROOT/tests/coverage_v2.sh" --merge "$dir/out" "$dir/shards" 2>&1)" || rc=$?
  [ "$rc" -eq 0 ] || _hi_why rc out || return 1
  files="$(cat "$dir/out/coverage-v2-pct/files" 2>&1)"
  [ "$files" = $' |    66.67%      2/3      common/x.sh\n |   100.00%      1/1      hi.sh' ] || _hi_why files out || return 1
  missed="$(cat "$dir/out/coverage-v2-pct/missed" 2>&1)"
  [ "$missed" = common/x.sh:4 ] || _hi_why missed || return 1
  pct="$(cat "$dir/out/coverage-v2-pct/pct" 2>&1)"
  [ "$pct" = 75.00 ] && [[ "$out" == *"bashcov reports 75.00% of lines executed"* ]] || _hi_why pct out || return 1
  out="$(cat "$dir/out/.resultset.json" 2>&1)"
  [[ "$out" == *'"one"'* && "$out" == *'"two"'* ]] || _hi_because "the union lacks a shard's suite: $out"
}

# ...and it publishes no figure where there is none to give: no shards, or
# shards that hold no line of the subject - a warning and exit 0 either way,
# since a badge is never a gate
function test_coverage_v2_merge_writes_no_figure_without_the_subject() {
  local dir="$_HI_WORKDIR/covempty" out rc=0
  mkdir -p "$dir/shards"
  out="$("$_HI_ROOT/tests/coverage_v2.sh" --merge "$dir/out" "$dir/shards" 2>&1)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *"nothing to merge"* ]] && [ ! -e "$dir/out/coverage-v2-pct/pct" ] || _hi_why rc out || return 1
  _hi_cov_resultset "$dir/shards/a/.resultset.json" one "$_HI_ROOT/tests/t.sh" '[1,0]'
  out="$("$_HI_ROOT/tests/coverage_v2.sh" --merge "$dir/out" "$dir/shards" 2>&1)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *"no product lines"* ]] && [ ! -e "$dir/out/coverage-v2-pct/pct" ] || _hi_why rc out
}

# tests/coverage_v2.sh --untested, in a tree of its own: of the lines
# changed since a revision, the ones the sweep missed, a run of them joined -
# and none that did not change, or that xtrace never prints (an array above
# its closing line, an empty case arm); the command after a trailing && is
# its own line, and listed.
function test_coverage_untested_lists_changed_lines_the_sweep_missed() {
  local home tree out rc=0
  home="$(_hi_scratch_tree covdiff link:common link:tests)"
  tree="$home/say-hi"
  cp -r "$(_hi_git_fixture)/.git" "$tree/.git"
  printf '%s\n' a b c d e f >"$tree/x.sh"
  git -C "$tree" add x.sh && git -C "$tree" commit -q -m x || _hi_why tree || return 1
  printf '%s\n' a B C d E F G 'v=(1' '  2)' '  y) ;;' 'true &&' '  z' >"$tree/x.sh"
  printf '%s\n' x.sh:1 x.sh:2 x.sh:3 x.sh:6 x.sh:7 x.sh:8 x.sh:9 x.sh:10 x.sh:12 >"$home/missed"
  out="$(_HI_HOME="$home" "$tree/tests/coverage_v2.sh" --untested HEAD "$home/missed" 2>&1)" || rc=$?
  [ "$rc" -eq 0 ] && [ "$out" = ' |   x.sh: 2-3, 6-7, 9, 12' ] || _hi_why rc out || return 1
  # a list that is not there is said, and is a failure
  out="$(_HI_HOME="$home" "$tree/tests/coverage_v2.sh" --untested HEAD "$home/none" 2>&1)" && rc=0 || rc=$?
  [ "$rc" -ne 0 ] && [[ "$out" == *"no list at $home/none"* ]] || _hi_why rc out
}

# coverage.yml's pull_request path is for same-repo PRs only: pages.yml reads
# the badge figures off the newest green run of it on branch `main`, which a
# fork PR opened from its own `main` is - its sweep would publish as the
# README's figure. The guard lives once, in `reuse`'s own gate step, and
# every sharded or gathering job reads its `sweep` output instead of
# re-deriving "a green push or a same-repo non-draft PR" itself
# - so a same-repo omission can only happen in the one place, not per job.
# gather-bashcov also comments on a same-repo PR whether or not this run swept,
# so its `if:` carries that direct check beside `sweep`.
function test_coverage_pr_runs_are_same_repo_only() {
  local workflow="$_HI_ROOT/.github/workflows/coverage.yml" gate job block bad=""
  local seen=0 jobs
  jobs="$(sed -n '/^jobs:$/,$p' "$workflow")"
  gate="$(printf '%s\n' "$jobs" | sed -n "/^  reuse:\$/,/^  [a-zA-Z][a-zA-Z0-9_-]*:\$/p")"
  # shellcheck disable=SC2016 # coverage.yml's literal source text
  [[ "$gate" == *"head.repo.full_name == github.repository"* && "$gate" == *'"$WR_EVENT" = push'* ]] ||
    _hi_because "reuse's gate step is missing the same-repo or green-push clause" || return 1
  while read -r job; do
    [ "$job" = reuse ] && continue
    block="$(printf '%s\n' "$jobs" | sed -n "/^  $job:\$/,/^  [a-zA-Z][a-zA-Z0-9_-]*:\$/p")"
    seen=$((seen + 1))
    printf '%s\n' "$block" | grep -q 'needs\.reuse\.outputs\.sweep' && continue
    printf '%s\n' "$block" | grep -qE "head\.repo\.full_name == github\.repository|event_name != 'pull_request'" ||
      bad="$bad $job"
  done < <(printf '%s\n' "$jobs" | sed -n 's/^  \([a-zA-Z][a-zA-Z0-9_-]*\):$/\1/p')
  [ "$seen" -gt 0 ] || _hi_because "no jobs read out of coverage.yml - has the file moved?" || return 1
  [ -z "$bad" ] || _hi_because "coverage.yml jobs a fork's PR could run:$bad"
}

# Each suite selectable on its own, and every group non-empty: together these
# are what makes `--group` a safe thing for CI to depend on.
# --group is what ci.yml invokes, so every group the table uses has to select
# at least one suite - and only suites of that group
#
# One check for every sharded workflow job: the runner's --shard slices its
# matrix names have to partition the group, or a suite never runs (or runs
# twice), dealt as the job deals them (its _HI_SHARD_BY). Each entry is a
# whole i/n slice. <job> scopes the sed extraction to
# that job's own block (through to the next top-level key) when several
# sharded jobs share a file (ci.yml); "-" reads the whole file
# (windows-client.yml holds just the one).
function _hi_shards_cover_group() {
  local workflow="$_HI_ROOT/.github/workflows/$1" job="$2" group="$3"
  local where="$1" block entry slices="" by got want
  [ "$job" = - ] || where="$1's $job"
  if [ "$job" = - ]; then
    block="$(<"$workflow")"
  else
    block="$(sed -n "/^  $job:\$/,/^  [a-zA-Z][a-zA-Z0-9_-]*:\$/p" "$workflow")"
  fi
  # dealt as the workflow deals them: by the cost table its _HI_SHARD_BY names
  by="$(printf '%s\n' "$block" | sed -n 's/^ *_HI_SHARD_BY: *//p' | head -1)"
  for entry in $(printf '%s\n' "$block" | sed -n 's/^ *shard: *\[\(.*\)\]/\1/p' | tr ',"' '  '); do
    slices="$slices$(_HI_SHARD_BY="$by" "$_HI_TEST_RUN" --group "$group" --shard "$entry" --list 2>/dev/null)"$'\n'
  done
  got="$(printf '%s' "$slices" | sort)"
  want="$("$_HI_TEST_RUN" --group "$group" --list 2>/dev/null | sort)"
  [ "$got" = "$want" ] || _hi_because "$where's shard matrix does not partition the $group group"
}

# The cost tables deal shards by suite name, so a suite renamed, removed, or
# added without its entry deals blind - one a table does not name costs 5.
# Each table names every suite it deals (coverage's every suite but the
# linter sweep its driver drops, the Windows client's the fast group,
# ci.yml's shards their e2e and backends groups) and none the suite table lacks.
function test_cost_tables_name_the_suites_they_deal() {
  local spec var group keys want n bad=""
  local names
  names=" $(_hi_runner_list | awk '{ printf "%s ", $2 }') "
  for spec in BASHCOV:- GITBASH:fast E2E:e2e BACKENDS:backends; do
    var="_HI_TEST_COSTS_${spec%%:*}" group="${spec#*:}"
    keys=" $(sed -n "/^$var=\"\$/,/^\"\$/p" "$_HI_TEST_RUN" | tr ' ' '\n' | sed -n 's/^\([a-z0-9_]*\):[0-9]*$/\1/p' | tr '\n' ' ') "
    [ "$keys" != "  " ] || {
      bad="$bad $var:(no table)"
      continue
    }
    for n in $keys; do
      case "$names" in *" $n "*) ;; *) bad="$bad $var:$n(stale)" ;; esac
    done
    if [ "$group" = - ]; then
      want="$(_hi_runner_list | awk '$2 != "shellcheck" { print $2 }')"
    else
      want="$("$_HI_TEST_RUN" --group "$group" --list 2>/dev/null | awk '{ print $2 }')"
    fi
    for n in $want; do
      case "$keys" in *" $n "*) ;; *) bad="$bad $var:$n(missing)" ;; esac
    done
  done
  [ -z "$bad" ] || _hi_because "cost tables out of step with the suite table:$bad - refresh them (tests/shard_costs.sh)"
}

# coverage.yml's sweep takes its slices dealt by bashcov's costs
# (tests/lib/coverage.sh), and its matrix still partitions the table
function test_coverage_shards_partition_by_cost() {
  local workflow="$_HI_ROOT/.github/workflows/coverage.yml" entry slices="" got want
  want="$(_hi_runner_list | sort)"
  for entry in $(sed -n "/^  shard-bashcov:\$/,/^  [a-zA-Z][a-zA-Z0-9_-]*:\$/p" "$workflow" | sed -n 's/^ *shard: *\[\(.*\)\]/\1/p' | tr ',"' '  '); do
    slices="$slices$(_HI_SHARD_BY=bashcov "$_HI_TEST_RUN" --shard "$entry" --list 2>/dev/null)"$'\n'
  done
  got="$(printf '%s' "$slices" | sed '/^$/d' | sort)"
  [ "$got" = "$want" ] ||
    _hi_because "shard-bashcov's slices miss or repeat: $(comm -3 <(printf '%s\n' "$got") <(printf '%s\n' "$want") | tr '\n' ' ')"
}

function test_every_group_selects_only_its_own_suites() {
  local group rows other
  while read -r group; do
    rows="$("$_HI_TEST_RUN" --group "$group" --list 2>/dev/null)"
    [ -n "$rows" ] || _hi_because "group selects nothing: $group" || return 1
    other="$(printf '%s\n' "$rows" | awk -v g="$group" '$1 != g')"
    [ -z "$other" ] || _hi_because "--group $group returned another group's suites: $other" || return 1
  done < <(_hi_runner_list | awk '!seen[$1]++ {print $1}')
}

function test_every_shipped_suite_script_exists_and_is_executable() {
  local entry path count=0
  local -a entries=()
  _hi_read_lines entries < <(grep -oE '^[[:space:]]*"[^":]+:[^":]+:[^"]+\.sh"$' "$_HI_TEST_RUN" | tr -d '" ')
  while read -r _ _; do count=$((count + 1)); done < <(_hi_runner_list)

  [ "${#entries[@]}" -gt 0 ] && [ "${#entries[@]}" -eq "$count" ] ||
    _hi_because "parsed ${#entries[@]} table entries out of $_HI_TEST_RUN, runner reports $count suites" || return 1

  for entry in "${entries[@]}"; do
    path="$_HI_ROOT/tests/${entry##*:}"
    [ -x "$path" ] || _hi_because "not executable: $path" || return 1
  done
}

# The reverse direction, which is the one that rots quietly: a
# tests/*/foo_test.sh on disk but missing from the table never runs anywhere,
# and nothing else would say so. Same parse of the table as the check above,
# diffed against what the tree actually holds.
function test_every_suite_script_on_disk_is_in_the_table() {
  local path rel missing=""
  local -a entries=()
  _hi_read_lines entries < <(grep -oE '^[[:space:]]*"[^":]+:[^":]+:[^"]+\.sh"$' "$_HI_TEST_RUN" | tr -d '" ')
  [ "${#entries[@]}" -gt 0 ] || _hi_because "parsed no table entries out of $_HI_TEST_RUN" || return 1
  for path in "$_HI_ROOT"/tests/*/*_test.sh; do
    rel="${path#"$_HI_ROOT/tests/"}"
    case " ${entries[*]} " in
    *":$rel "*) ;;
    *) missing="$missing $rel" ;;
    esac
  done
  [ -z "$missing" ] || _hi_because "suites on disk but not in the runner's table:$missing"
}

# _hi_tool_tree <name> <tool...> - a tree under $_HI_WORKDIR/<name> holding
# copies of the named tests/ tools, each of which finds its tree from its own
# path and writes under that tree's local/; prints the tree
function _hi_tool_tree() {
  local tree="$_HI_WORKDIR/$1/say-hi" tool
  shift
  mkdir -p "$tree/tests"
  for tool in "$@"; do cp "$_HI_ROOT/tests/$tool" "$tree/tests/$tool"; done
  printf '%s' "$tree"
}

# tests/run_cases.sh: of a suite's cases, the ones a word names and no other,
# a continued line read as one, run with no inherited _HI_*, the suite's
# status its own, and the copy it ran gone after
function test_run_cases_runs_the_named_cases_alone() {
  local tree out rc=0
  tree="$(_hi_tool_tree runcases run_cases.sh)"
  # shellcheck disable=SC2016 # the stand-in harness's own text
  printf '%s\n' 'function _hi_check() { printf "ran:%s\n" "$2"; }' >"$tree/tests/test_lib.sh"
  # shellcheck disable=SC2016 # the stand-in suite's own text
  printf '%s\n' 'source "$_HI_TEST_LIB"' \
    'printf "stray:%s beside:%s\n" "${_HI_STRAY:-none}" "${BASH_SOURCE[0]%/*}"' \
    '_hi_check one test_one' "_hi_check two \\" '  test_two' '_hi_check three test_three' 'exit 3' \
    >"$tree/tests/mini_test.sh"
  out="$(_HI_STRAY=1 "$tree/tests/run_cases.sh" mini_test.sh test_two three 2>&1)" || rc=$?
  [ "$rc" -eq 3 ] && [ "$out" = "stray:none beside:$tree/tests"$'\n'"ran:test_two"$'\n'"ran:test_three" ] ||
    _hi_why rc out || return 1
  out="$(ls "$tree/local" 2>&1)"
  [ -z "$out" ] || _hi_because "run_cases.sh left its copy behind: $out" || return 1
  out="$("$tree/tests/run_cases.sh" none_test.sh x 2>&1)" && rc=0 || rc=$?
  [ "$rc" -eq 2 ] && [[ "$out" == *"no suite at $tree/tests/none_test.sh"* ]] || _hi_why rc out
}

# _hi_trace_tree <name> - a _hi_tool_tree of the trace tools and a suite table
# of three: in the fast group one suite of many traced lines and one of few
function _hi_trace_tree() {
  local tree
  tree="$(_hi_tool_tree "$1" trace_volume.sh trace_sweep.sh)"
  printf '%s\n' '  "fast:idle:idle_test.sh"' '  "fast:busy:busy_test.sh"' '  "ci:other:idle_test.sh"' \
    >"$tree/tests/test_runner.sh"
  printf '%s\n' 'function busy_work() { for i in 1 2 3 4 5 6 7 8 9; do :; done; }' busy_work \
    >"$tree/tests/busy_test.sh"
  printf '%s\n' ':' >"$tree/tests/idle_test.sh"
  printf '%s' "$tree"
}

# tests/trace_volume.sh: a suite from the table run under xtrace, its trace
# lines counted by file and by function into local/trace-<suite>/, the raw
# trace dropped. Run as from a prompt: a coverage sweep's own xtrace stays out.
function test_trace_volume_counts_a_suites_trace_lines() {
  local tree out rc=0
  tree="$(_hi_trace_tree tracevolume)"
  out="$(env -u SHELLOPTS -u BASH_XTRACEFD "$tree/tests/trace_volume.sh" busy 5 2>&1)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == "busy: exit 0, "*" trace lines"$'\n'* && "$out" == *" busy_test.sh:busy_work"* ]] ||
    _hi_why rc out || return 1
  [ -f "$tree/local/trace-busy/volume.txt" ] && [ ! -e "$tree/local/trace-busy/trace" ] ||
    _hi_because "no volume.txt, or the raw trace kept, in $tree/local/trace-busy" || return 1
  out="$(env -u SHELLOPTS -u BASH_XTRACEFD "$tree/tests/trace_volume.sh" nosuch 2>&1)" && rc=0 || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"no suite nosuch in tests/test_runner.sh"* ]] || _hi_why rc out
}

# tests/trace_sweep.sh: every suite of the groups named and no other group's,
# ranked by trace lines into local/trace-sweep.txt
function test_trace_sweep_ranks_a_groups_suites() {
  local tree out rc=0
  tree="$(_hi_trace_tree tracesweep)"
  out="$(env -u SHELLOPTS -u BASH_XTRACEFD "$tree/tests/trace_sweep.sh" 2 fast 2>&1)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == "busy: exit 0, "*$'\n'"idle: exit 0, "*" trace lines" && "$out" != *other:* ]] ||
    _hi_why rc out || return 1
  [ -f "$tree/local/trace-sweep.txt" ] || _hi_because "no ranking at $tree/local/trace-sweep.txt"
}

# _hi_gh_stub <dir> - a gh in <dir> that answers shard_costs.sh's calls: the
# repository, two job ids for any run, a job's name, and a job's log from
# <dir>/log.<id>
function _hi_gh_stub() {
  # shellcheck disable=SC2016 # the stub's own text
  _hi_script "$1/gh" '#!/usr/bin/env bash' 'case "$*" in' \
    '"repo view"*) printf "o/r\n" ;;' \
    '*/jobs\?per_page=*) printf "11\n12\n" ;;' \
    '*/logs) id="${3%/logs}" && cat "${0%/*}/log.${id##*/}" ;;' \
    '*"--jq .name") printf "bashcov over the suite sweep (%s)\n" "${2##*/}" ;;' \
    '*) exit 1 ;;' 'esac'
}

# tests/shard_costs.sh over a stand-in gh: a run's summary tables read into a
# cost table, a suite in two jobs keeping the larger figure and a row outside
# the summary left out; then a coverage run's tracing stamps, each suite timed
# to the next stamp or its job's end
function test_shard_costs_reads_a_run_into_cost_tables() {
  local tree bin="$_HI_WORKDIR/shardgh" at=2026-01-01T00 out err rc=0
  tree="$(_hi_tool_tree shardcosts shard_costs.sh)"
  _hi_gh_stub "$bin"
  printf '%s\n' "$at:00:00.0000000Z coverage: tracing alpha" "$at:00:30.0000000Z coverage: tracing beta" \
    "$at:01:10.0000000Z Post job cleanup." "$at:02:00.0000000Z | early PASS 50.0s" \
    "$at:02:00.0000000Z = Summary =" "$at:02:00.0000000Z | SUITE STATUS TIME" \
    "$at:02:00.0000000Z | alpha PASS 12.4s" "$at:02:00.0000000Z | beta FAILED 3.6s" \
    "$at:02:00.0000000Z | TOTAL 16.0s" >"$bin/log.11"
  printf '%s\n' "$at:00:05.0000000Z coverage: tracing gamma" "$at:00:25.0000000Z Post job cleanup." \
    "$at:02:00.0000000Z = Summary =" "$at:02:00.0000000Z | alpha PASS 20.6s" \
    "$at:02:00.0000000Z | TOTAL 20.6s" >"$bin/log.12"
  out="$(PATH="$bin:$PATH" "$tree/tests/shard_costs.sh" 7 '^e2e' E2E 2>"$bin/err")" || rc=$?
  err="$(cat "$bin/err")"
  [ "$rc" -eq 0 ] && [ "$out" = $'_HI_TEST_COSTS_E2E="\n  alpha:21 beta:4\n"' ] && [ "$err" = "# 2 suites, 25s" ] ||
    _hi_why rc out err || return 1
  [ -s "$tree/local/shard-costs-7.txt" ] || _hi_because "no rows at $tree/local/shard-costs-7.txt" || return 1
  out="$(PATH="$bin:$PATH" "$tree/tests/shard_costs.sh" 8 --coverage 2>"$bin/err")" || rc=$?
  err="$(cat "$bin/err")"
  [ "$rc" -eq 0 ] && [ "$out" = $'_HI_TEST_COSTS_BASHCOV="\n  beta:40 alpha:30 gamma:20\n"' ] || _hi_why rc out err
}

# tests/bsd_vm.sh with no VM up: its usage for no command, through the last
# example, and sync and down each saying there is none
function test_bsd_vm_says_when_no_vm_is_up() {
  local tree out rc=0
  tree="$(_hi_tool_tree bsdvm bsd_vm.sh)"
  out="$("$tree/tests/bsd_vm.sh" 2>&1)" || rc=$?
  [ "$rc" -eq 2 ] && [[ "$out" == *"Usage: tests/bsd_vm.sh <command> [args]"*"tests/bsd_vm.sh sh "* ]] ||
    _hi_why rc out || return 1
  out="$("$tree/tests/bsd_vm.sh" sync 2>&1)" && rc=0 || rc=$?
  [ "$rc" -eq 1 ] && [ "$out" = "VM not running: tests/bsd_vm.sh up" ] || _hi_why rc out || return 1
  out="$("$tree/tests/bsd_vm.sh" down 2>&1)" && rc=0 || rc=$?
  [ "$rc" -eq 0 ] && [ "$out" = "not running" ] || _hi_why rc out
}

function run_runner_ci_tests() {
  _hi_runner_begin

  _hi_h1 "Testing tests/test_runner.sh (ci)"

  _hi_h2 "Testing: the shipped table"
  _hi_check "Lists a group and name per suite" test_shipped_table_lists_a_group_and_name_per_suite
  _hi_check "--list-paths adds a readable path" test_list_paths_adds_a_readable_path_per_suite
  _hi_check "--list-paths agrees with --list" test_list_paths_matches_list
  # A contract with every sharded job: the slices CI runs under Git Bash and
  # on ci.yml's e2e runners are exactly their group.
  _hi_check "The Windows client's shards cover the fast group" _hi_shards_cover_group windows-client.yml - fast
  _hi_check "The OpenBSD job's shards cover the fast group" _hi_shards_cover_group openbsd-e2e.yml - fast
  _hi_check "Each cost table names the suites it deals" test_cost_tables_name_the_suites_they_deal
  _hi_check "ci.yml's e2e shards cover the e2e group" _hi_shards_cover_group ci.yml e2e e2e
  _hi_check "ci.yml's e2e-backends shards cover the backends group" _hi_shards_cover_group ci.yml e2e-backends backends
  _hi_check "coverage.yml's shards partition the table, dealt by bashcov's costs" test_coverage_shards_partition_by_cost
  _hi_check "Every shipped path exists and is executable" test_every_shipped_suite_script_exists_and_is_executable
  _hi_check "Every suite on disk is in the table" test_every_suite_script_on_disk_is_in_the_table
  _hi_check "CI runs every group in the table" test_ci_runs_every_group_in_the_table
  _hi_check "the coverage driver shims sh to bash before sweeping" test_coverage_driver_shims_sh_to_bash
  _hi_check "coverage.yml runs a PR's sweep for same-repo PRs only" test_coverage_pr_runs_are_same_repo_only
  _hi_check "coverage_v2.sh --untested lists the changed lines the sweep missed" test_coverage_untested_lists_changed_lines_the_sweep_missed
  _hi_check_requires ruby "coverage_v2.sh --merge ranks and figures the subject alone" test_coverage_v2_merge_reports_the_subject_alone
  _hi_check_requires ruby "...and writes no figure where the subject has no line" test_coverage_v2_merge_writes_no_figure_without_the_subject
  _hi_check "Each group selects only its own" test_every_group_selects_only_its_own_suites

  _hi_h2 "Testing: the dev tools beside the runner"
  _hi_check "run_cases.sh runs the cases a word names and no other" test_run_cases_runs_the_named_cases_alone
  _hi_check "trace_volume.sh counts a suite's trace lines by file and function" test_trace_volume_counts_a_suites_trace_lines
  _hi_check "trace_sweep.sh ranks the suites of the groups named" test_trace_sweep_ranks_a_groups_suites
  _hi_check_requires python3 "shard_costs.sh reads a run's summaries and a coverage run's stamps into cost tables" test_shard_costs_reads_a_run_into_cost_tables
  _hi_check "bsd_vm.sh says so when no VM is up" test_bsd_vm_says_when_no_vm_is_up

  _hi_suite_end "test_runner.sh (ci)"
}

run_runner_ci_tests
