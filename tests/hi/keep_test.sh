#!/usr/bin/env bash
# tests/hi/keep_test.sh - the kept session, client half: --keep, --no-keep and
# --end in _hi_parse, which connects carry the reattach and the start, and the
# sh those two put on a target, run under a real sh against tmux, zellij and
# screen shims that log their argv. The owner pane's half is load_test.sh's.
#
# GLOSSARY: HI.30 + HI.34
# SC2016: the scripts and the parsed-state strings expand where they are run
# shellcheck disable=SC2329,SC2317,SC2030,SC2031,SC2016
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"
# shellcheck source=../../hi.sh
source "$_HI_LAUNCHER"

# the client's username, whose hash ends every session name: pinned, so the
# names the cases spell hold whoever runs the suite. $_HI_KEEP_KEY is that
# hash, and the hi.keep the kept-from-inside cases read carries the same name
_HI_LOCAL_USER=me
_hi_hash me _HI_KEEP_KEY
printf -v _HI_KEEP_KEY '%x' "$_HI_KEEP_KEY"

# _hi_keep_shims - a directory of tmux, zellij, screen and bash stand-ins,
# printed. Each appends its name in capitals and its argv to $_HI_TEST_LOG.
# tmux's has-session exits $_HI_TEST_HAS (1: no such session), `screen -ls`
# prints $_HI_TEST_SCREENS, `zellij ls` $_HI_TEST_ZELLIJ and its options' help
# $_HI_TEST_ZOPTS, and `tmux -V` and `zellij --version` $_HI_TEST_TMUXV and
# $_HI_TEST_ZELLIJV. A tmux or zellij that starts a session leaves its own
# environment in $_HI_TEST_LOG.env, and zellij its layout in $_HI_TEST_LOG.kdl.
# keepzbin beside it holds zellij and bash alone, for a target with no tmux.
# Built once a suite: the cases only run them.
function _hi_keep_shims() {
  local bin="${_HI_SUITE_WORKDIR:-$_HI_WORKDIR}/keepbin"
  if [ ! -d "$bin" ]; then
    mkdir -p "$bin" "${bin%/*}/keepzbin"
    _hi_script "$bin/zellij" <<'SHIM'
#!/bin/sh
printf 'ZELLIJ %s\n' "$*" >>"$_HI_TEST_LOG"
case "$1" in
ls) printf '%b' "${_HI_TEST_ZELLIJ:-}" ;;
options) printf '%b' "${_HI_TEST_ZOPTS:-}" ;;
--version) printf '%b' "${_HI_TEST_ZELLIJV:-}" ;;
-s | --config-dir)
  env >"$_HI_TEST_LOG.env"
  for a in "$@"; do
    case "$a" in *.kdl) cat "$a" >"$_HI_TEST_LOG.kdl" ;; esac
  done
  ;;
esac
exit 0
SHIM
    _hi_script "$bin/tmux" <<'SHIM'
#!/bin/sh
printf 'TMUX %s\n' "$*" >>"$_HI_TEST_LOG"
case "$1" in
has-session) exit "${_HI_TEST_HAS:-1}" ;;
-V) printf '%b' "${_HI_TEST_TMUXV:-}" ;;
new-session | -f) env >"$_HI_TEST_LOG.env" ;;
esac
exit 0
SHIM
    _hi_script "$bin/screen" <<'SHIM'
#!/bin/sh
printf 'SCREEN %s\n' "$*" >>"$_HI_TEST_LOG"
case "$1" in -ls) printf '%b' "${_HI_TEST_SCREENS:-}" ;; esac
exit 0
SHIM
    _hi_script "$bin/bash" '#!/bin/sh' 'printf '\''BASH %s\n'\'' "$*" >>"$_HI_TEST_LOG"'
    cp "$bin/zellij" "$bin/bash" "${bin%/*}/keepzbin/"
  fi
  printf '%s' "$bin"
}

# _hi_keep_sh [--pty] <log> <script> [NAME=value...] - <script> under sh with
# the shims first on PATH and the pairs in its environment, with --pty on a
# terminal, which is what attaches and starts; prints what it wrote, then the
# log
function _hi_keep_sh() {
  local -a pty=()
  if [ "$1" = --pty ]; then
    pty=(python3 -c "$_HI_PTY_SPAWN")
    shift
  fi
  local log="$1" script="$2" bin
  shift 2
  bin="$_HI_KEEP_SHIMS"
  : >"$log"
  env _HI_TEST_LOG="$log" PATH="$bin:$PATH" "$@" ${pty[@]+"${pty[@]}"} sh -c "$script" </dev/null 2>&1 || true
  cat "$log"
}

# _hi_dead_pid <outvar> - the pid of a process that has exited
function _hi_dead_pid() {
  sleep 0 &
  wait "$!" && printf -v "$1" '%s' "$!"
}

# _hi_keep_mktemp <dir> - a mktemp in <dir>/bin that answers in <dir>, since
# macOS's -t goes to the account's temp directory whatever $TMPDIR says
function _hi_keep_mktemp() { _hi_script "$1/bin/mktemp" '#!/bin/sh' 'mkdir -p "$_HI_TEST_TMP/u.hi.probe" && printf "%s\n" "$_HI_TEST_TMP/u.hi.probe"'; }

# ...on a target whose one multiplexer is zellij: the zellij and bash shims,
# and the tools the script itself runs
function _hi_keep_zpty() {
  local log="$1" script="$2" path
  shift 2
  path="$_HI_KEEP_SHIMS"
  path="${path%/*}/keepzbin:$(_hi_real_path keepztools sh sed awk date env grep cat mkdir)"
  : >"$log"
  env _HI_TEST_LOG="$log" "$@" python3 -c "$_HI_PTY_SPAWN" env PATH="$path" sh -c "$script" </dev/null 2>&1 || true
  cat "$log"
}

# the start block as a script that stands alone: what the unpack would have
# left in the environment, the reattach it follows, then the block. The tree
# is at [root], $_HI_WORKDIR/t unless a case names one, with the tree's
# common/mux.sh linked in: the block starts the multiplexer through it.
function _hi_keep_start_script() {
  local t="${1:-$_HI_WORKDIR/t}"
  mkdir -p "$t/say-hi/common" && ln -sfn "$_HI_ROOT/common/mux.sh" "$t/say-hi/common/mux.sh"
  DOMAIN=box KEEP=1 CMDARG="" _hi_remote_preamble
  DOMAIN=box KEEP=1 CMDARG="" _hi_keep_attach
  printf '%s\n' "export _HI_HOME=$t _HI_ROOT=$t/say-hi _HI_CONFIG_DIR=$t/say-hi/config _HI_CLEANUP=$t" \
    '_hi_rc_dir=$_HI_ROOT _HI_CONNECT_PREFIX=" 1K" _HI_CONNECT_TIME=0.1 _HI_COPY_TIME=0.1'
  DOMAIN=box KEEP=1 CMDARG="" _hi_keep_start
}

function test_keep_flags_set_keep_ahead_of_the_target() {
  local out
  out="$(
    _hi_parse --keep myhost >/dev/null 2>&1
    printf '%s|%s|%s' "${KEEP:-unset}" "${END:-unset}" "$DOMAIN"
  )"
  [ "$out" = "1|unset|myhost" ] || _hi_because "--keep: $out" || return 1
  out="$(
    _hi_parse --keep --no-keep myhost >/dev/null 2>&1
    printf '%s' "${KEEP:-unset}"
  )"
  [ "$out" = 0 ] || _hi_because "--keep --no-keep: $out" || return 1
  out="$(
    _hi_parse --no-keep --keep myhost >/dev/null 2>&1
    printf '%s' "${KEEP:-unset}"
  )"
  [ "$out" = 1 ] || _hi_because "--no-keep --keep: $out" || return 1
  out="$(
    _hi_parse --end myhost >/dev/null 2>&1
    printf '%s|%s' "${KEEP:-unset}" "${END:-unset}"
  )"
  [ "$out" = "unset|1" ] || _hi_because "--end: $out"
}

function test_keep_flags_after_the_target_are_refused() {
  local flag out rc
  for flag in --keep --no-keep --end; do
    rc=0
    out="$( (_hi_parse myhost "$flag" 2>&1 >/dev/null) )" || rc=$?
    [ "$rc" -eq 1 ] && [[ "$out" == *"$flag goes before the target"* ]] || _hi_because "$flag: $rc, $out" || return 1
  done
}

# <KEEP> <_HI_KEEP> <CMDARG> -> "<probes><starts>", a 1 for each that holds
function _hi_keep_verdict() {
  local KEEP="$1" _HI_KEEP="$2" CMDARG="$3" out=""
  if _hi_keep_probes; then out=1; else out=0; fi
  if _hi_keep_starts; then out="${out}1"; else out="${out}0"; fi
  printf '%s' "$out"
}

# every session looks for a kept one; only --keep or the setting starts one;
# --no-keep and a command do neither
function test_keep_verdicts_follow_the_flags_and_the_setting() {
  local row k s c want
  for row in '|0||10' '1|0||11' '|1||11' '0|1||00' '1|1|ls; exit|00' '|0|ls; exit|00'; do
    IFS='|' read -r k s c want <<<"$row"
    _hi_prints "$want" _hi_keep_verdict "$k" "$s" "$c" || return 1
  done
}

function _hi_keep_script_for() { # <KEEP> <CMDARG> - the whole remote script
  local size=1K bootloader=BOOT overlay_line="" script
  DOMAIN=box KEEP="$1" CMDARG="$2" _hi_remote_script script
  printf '%s\n' "$script"
}

# the reattach sits between the preamble and the unpack, so a hit leaves
# nothing new on the target
function test_keep_reattach_rides_ahead_of_the_unpack() {
  local out
  out="$(_hi_keep_script_for '' '')"
  _hi_before "$out" 'tmux attach-session' 'mktemp -d' || _hi_because "no reattach ahead of the unpack" || return 1
  _hi_before "$out" 'export TERM=xterm-256color' 'tmux attach-session' || _hi_because "the reattach is ahead of the TERM fallback" || return 1
  [[ "$out" == *"trap '[ ! -d \"\$_HI_CLEANUP\" ] || [ -e \"\$_HI_ROOT/hi.kept\" ] || [ -e \"\$_HI_ROOT/hi.hold\" ] || rm -rf \$_HI_CLEANUP' exit"* ]] ||
    _hi_because "a plain connect's trap does not stand down for a tree already gone, a session kept from inside, or one that holds" || return 1
  # a tree a drop left is looked for once the sweep is done, and the unpack
  # is the part it replaces
  _hi_before "$out" '/say-hi/hi.pid; do' '_hi_held=$' && _hi_before "$out" '_hi_held=1' 'if \[ -z "$_hi_held" \]' &&
    _hi_before "$out" 'if \[ -z "$_hi_held" \]' 'tar -x' && [[ "$out" == *'tar -x'*$'\n      fi\n      export _HI_CONNECT_PREFIX'* ]] ||
    _hi_because "the held tree is not taken between the sweep and the unpack" || return 1
  [[ "$out" == *"export _HI_KEEP_AS='box'"* ]] || _hi_because "the session is not told its target's name" || return 1
  _hi_before "$out" 'mkdir "$_HI_ROOT"' '/say-hi/hi.pid; do' || _hi_because "no sweep once it has a tree" || return 1
  [[ "$out" != *'new-session'* ]] || _hi_because "a plain connect starts a session" || return 1
  # its status is its word on a kept session, off the attach and at its end
  [[ "$out" == *"_hi_kept_note ' hi:' && exit 86"* && "$out" == *$'      [ -e "$_HI_ROOT/hi.kept" ] && _hi_kept && exit 86\n      exit 0' ]] ||
    _hi_because "the script does not say how it ends, or looks for a session where no hi --keep left a claim" || return 1
  [[ "$out" != *'is gone'* ]] || _hi_because "a client that expected no session warns of one gone" || return 1
  out="$(_HI_KEEP_EXPECTED=1 _hi_keep_script_for '' '')"
  _hi_before "$out" 'tmux attach-session' 'is gone' || _hi_because "no warning past the attach for a client that expected a session" || return 1
  _hi_before "$out" 'is gone' 'export _HI_KEEP_AS' || _hi_because "the warning is not ahead of the unpack"
}

# 86 off a session still kept once its client is back
function test_keep_script_ends_86_off_a_kept_session() {
  local log="$_HI_WORKDIR/ends86.log" script out
  script="$(DOMAIN=box KEEP='' CMDARG='' _hi_keep_attach)"
  # shellcheck disable=SC2016 # the shim's sh expands it
  out="$(_hi_keep_sh --pty "$log" 'sh -c "$S"; echo "RC=$?"' S="$script" _HI_TEST_HAS=0)"
  [[ "$out" == *"is kept"*"RC=86"* ]] || _hi_because "detached from a kept session: $out"
}

# 0 where it leaves none; and where the client expected one and the target
# holds none, the script says so and goes on
function test_keep_script_says_how_it_ends_and_what_is_gone() {
  local log="$_HI_WORKDIR/ends.log" script out
  # shellcheck disable=SC2016 # the shim's sh expands it
  out="$(_hi_keep_sh "$log" 'sh -c "$S"; echo "RC=$?"' S="$(DOMAIN=box _hi_keep_find)"$'\n_hi_kept && exit 86\nexit 0' _HI_TEST_HAS=1)"
  [[ "$out" == *"RC=0"* ]] || _hi_because "a script that leaves no session: $out" || return 1
  script="$(DOMAIN=box KEEP='' CMDARG='' _HI_KEEP_EXPECTED=1 _hi_keep_attach)"
  out="$(_hi_keep_sh "$log" "$script" _HI_TEST_HAS=1)"
  [[ "$out" == *"hi: the kept session on [box] is gone"* ]] || _hi_because "an expected session that is gone: $out" || return 1
  out="$(_hi_keep_sh "$log" "$script" _HI_TEST_HAS=0)"
  [[ "$out" != *"is gone"* ]] || _hi_because "a session that is there was called gone: $out" || return 1
  # ...and a target with none of the three held none to lose
  out="$(env PATH="$(_hi_real_path keepnomux sh)" sh -c "$script" </dev/null 2>&1 || true)"
  [[ "$out" != *"is gone"* ]] || _hi_because "a target with no multiplexer was told of one gone: $out"
}

# the next connect removes the tree of a session that died with no exit
# hook: one whose claim names no process still running - an owner pane's or
# that of the shell it was kept from in hi.kept, any other session's in
# hi.pid, a held tree's timer in hi.held. A claim not written yet, a tree
# with none, another account's, and a dead session's that a live kept one or
# a running timer claims are left.
function test_keep_sweep_removes_the_tree_of_a_dead_owner_pane() {
  local d="$_HI_WORKDIR/sweep" dead n out
  _hi_dead_pid dead
  for n in u.hi.dead u.hi.both u.hi.live u.hi.outer u.hi.unclaimed u.hi.plain u.hi.new v.hi.other \
    u.hi.gone u.hi.here u.hi.handed u.hi.held u.hi.unheld; do
    mkdir -p "$d/$n/say-hi"
  done
  printf '%s\n' "$dead" >"$d/u.hi.held/say-hi/hi.pid"
  printf '%s %s hi-box\n' "$$" "$dead" >"$d/u.hi.held/say-hi/hi.held"
  printf '%s\n' "$dead" >"$d/u.hi.unheld/say-hi/hi.pid"
  printf '%s %s hi-box\n' "$dead" "$dead" >"$d/u.hi.unheld/say-hi/hi.held"
  printf '%s\n' "$dead" >"$d/u.hi.gone/say-hi/hi.pid"
  printf '%s\n' "$$" >"$d/u.hi.here/say-hi/hi.pid"
  printf '%s\n' "$dead" >"$d/u.hi.handed/say-hi/hi.pid"
  printf '%s \n' "$$" >"$d/u.hi.handed/say-hi/hi.kept"
  printf '%s \n' "$dead" >"$d/u.hi.dead/say-hi/hi.kept"
  printf '%s %s\n' "$dead" "$dead" >"$d/u.hi.both/say-hi/hi.kept"
  printf '%s \n' "$$" >"$d/u.hi.live/say-hi/hi.kept"
  printf '%s %s\n' "$dead" "$$" >"$d/u.hi.outer/say-hi/hi.kept"
  : >"$d/u.hi.unclaimed/say-hi/hi.kept"
  printf '%s \n' "$dead" >"$d/v.hi.other/say-hi/hi.kept"
  out="$(_HI_HOME="$d/u.hi.new" sh -c "$(_hi_keep_sweep)" 2>&1)" || _hi_because "the sweep failed: $out" || return 1
  [ -z "$out" ] || _hi_because "the sweep said: $out" || return 1
  for n in u.hi.dead u.hi.both u.hi.gone u.hi.unheld; do
    [ ! -e "$d/$n" ] || _hi_because "$n is still there" || return 1
  done
  for n in u.hi.live u.hi.outer u.hi.unclaimed u.hi.plain u.hi.new v.hi.other u.hi.here u.hi.handed u.hi.held; do
    [ -d "$d/$n/say-hi" ] || _hi_because "$n was taken" || return 1
  done
  # ...and with nothing beside it, nothing is said
  mkdir -p "$d/alone/u.hi.new"
  out="$(_HI_HOME="$d/alone/u.hi.new" sh -c "$(_hi_keep_sweep)" 2>&1)" || _hi_because "alone, the sweep failed: $out" || return 1
  [ -z "$out" ] || _hi_because "alone, the sweep said: $out"
}

# _hi_mux_kill ends a session each multiplexer's own way, screen by its
# session's own id
function test_mux_kill_spells_each_tool_s_kill() {
  local log="$_HI_WORKDIR/muxkill.log" bin got m
  bin="$_HI_KEEP_SHIMS"
  : >"$log"
  for m in tmux zellij screen; do
    _HI_TEST_LOG="$log" PATH="$bin:$PATH" _hi_mux_kill "$m" hi-box 411.hi-box
  done
  got="$(cat "$log")"
  [ "$got" = "TMUX kill-session -t =hi-box
ZELLIJ kill-session hi-box
SCREEN -S 411.hi-box -X quit" ] || _hi_why got
}

# ...and after hi --end, the session it ended ($_hi_endname) goes even with its
# pane still running: zellij can end a pane late, or with no hangup to run
# its exit hook. Another live session stays.
function test_keep_sweep_takes_the_session_hi_end_ended() {
  local d="$_HI_WORKDIR/sweep-end" out n
  mkdir -p "$d/u.hi.new" "$d/u.hi.ended/say-hi" "$d/u.hi.kept/say-hi"
  printf '%s - hi-box\n' "$$" >"$d/u.hi.ended/say-hi/hi.kept"
  printf '%s - hi-other\n' "$$" >"$d/u.hi.kept/say-hi/hi.kept"
  out="$(_HI_HOME="$d/u.hi.new" _hi_endname=hi-box sh -c "$(_hi_keep_sweep)" 2>&1)" || _hi_because "the sweep failed: $out" || return 1
  [ ! -e "$d/u.hi.ended" ] || _hi_because "the ended session's tree is still there" || return 1
  [ -d "$d/u.hi.kept/say-hi" ] || _hi_because "another live session's tree was taken"
}

function test_keep_leaves_a_command_and_no_keep_alone() {
  local out
  for out in "$(_hi_keep_script_for 1 'ls; exit')" "$(_hi_keep_script_for 0 '')"; do
    [[ "$out" != *_hi_kept* && "$out" != *attach-session* && "$out" != *_HI_KEEP_AS* && "$out" != *hi.kept* &&
      "$out" != *'exit 86'* &&
      "$out" == *"trap '[ ! -d \"\$_HI_CLEANUP\" ] || rm -rf \$_HI_CLEANUP' exit"* ]] || _hi_why out _HI_CLEANUP || return 1
  done
}

# switched off, a connect carries none of the kept session whatever the flag
# and the default say, nothing is retried, and each flag is refused with the
# switch named - as it is in a session whose tree came without keep.sh
function test_keep_switched_off_sends_none_of_it() {
  local out rc=0
  out="$(_HI_DISABLE_KEEP=1 _HI_KEEP=1 _hi_keep_script_for 1 '')"
  [[ "$out" != *_hi_kept* && "$out" != *attach-session* && "$out" != *new-session* && "$out" != *_HI_KEEP_AS* &&
    "$out" != *hi.kept* && "$out" != *hi.held* && "$out" != *hi.pid* && "$out" != *'exit 86'* &&
    "$out" == *"trap '[ ! -d \"\$_HI_CLEANUP\" ] || rm -rf \$_HI_CLEANUP' exit"* ]] || _hi_why out || return 1
  out="$(
    function _say_hi() { printf 'try\n' && return 255; }
    function _hi_keep_at_tty() { return 0; }
    DOMAIN=box KEEP=1 CMDARG="" _HI_DISABLE_KEEP=1 _hi_keep_connect "$_HI_WORKDIR/off.log" || printf 'rc=%s' "$?"
  )"
  [ "$out" = $'try\nrc=255' ] || _hi_because "a dropped connect, switched off: $out" || return 1
  out="$( (_HI_DISABLE_KEEP=1 KEEP=1 END=0 _hi_keep_refuse) 2>&1)" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"--keep: the kept session is switched off (_HI_DISABLE_KEEP=1)"* ]] ||
    _hi_because "--keep, switched off: $rc, $out" || return 1
  rc=0
  out="$( (
    function _hi_keep_off() { :; }
    _HI_DISABLE_KEEP=0 KEEP="" END=1 _hi_keep_refuse
  ) 2>&1)" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"--end: the kept session is switched off (_HI_DISABLE_KEEP=1)"* ]] ||
    _hi_because "--end, in a tree without keep.sh: $rc, $out" || return 1
  out="$( (_HI_DISABLE_KEEP=0 KEEP=1 END=0 _hi_keep_refuse) 2>&1)" || _hi_because "--keep was refused with the switch unset: $out" || return 1
  [ -z "$out" ] || _hi_because "the switch unset said: $out"
}

# a tree that came without common/keep.sh, which is what the switch sends,
# runs on hi.sh's stand-ins: hi answers, and --keep is refused as switched off
function test_a_tree_without_keep_sh_runs_on_the_stand_ins() {
  local t out rc=0
  t="$(_hi_scratch_tree nokeep-hi common config scripts link:hi.sh)"
  rm -f "$t/say-hi/common/keep.sh"
  out="$(_HI_RELEASE=1.2.3 _HI_HOME="$t" _HI_ROOT="$t/say-hi" bash "$t/say-hi/hi.sh" --version 2>&1)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *1.2.3* ]] || _hi_because "--version without keep.sh: $rc, $out" || return 1
  out="$(_HI_HOME="$t" _HI_ROOT="$t/say-hi" bash "$t/say-hi/hi.sh" --keep box 2>&1)" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"--keep: the kept session is switched off (_HI_DISABLE_KEEP=1)"* ]] ||
    _hi_because "--keep box without keep.sh: $rc, $out"
}

# a dropped link runs the bootstrap's exit trap where sh is bash, so on a
# connect that keeps, the trap asks before it removes the tree
function test_keep_start_guards_the_trap_and_starts_the_owner_pane() {
  local out
  out="$(_hi_keep_script_for 1 '')"
  [[ "$out" == *"trap '[ ! -d \"\$_HI_CLEANUP\" ] || _hi_kept || [ -e \"\$_HI_ROOT/hi.hold\" ] || rm -rf \$_HI_CLEANUP' exit"* ]] || _hi_because "the trap is not guarded" || return 1
  [[ "$out" == *'tmux) set -- new-session -s "$_hi_kn" "$@" ;;'* && "$out" == *'screen) set -- -S "$_hi_kn" "$@" ;;'* &&
    "$out" == *'exec sh "$_hi_rc_dir/common/mux.sh" "$_hi_k" "$@"'* ]] || _hi_because "no owner pane start" || return 1
  [[ "$out" == *'bash --rcfile "$_hi_rc_dir/hi.bashrc" -i'* ]] || _hi_because "the pane is not the bash handoff"
}

# _hi_kept, as the target runs it: "<status>|<multiplexer>|<screen id>"
function _hi_kept_answer() {
  _hi_keep_sh "$_HI_WORKDIR/kept.log" "$(DOMAIN=box _hi_keep_find)"'
_hi_kept; printf "%s|%s|%s\n" "$?" "$_hi_k" "${_hi_ks:-}"' "$@" | sed -n '1p'
}

function test_kept_asks_tmux_then_zellij_then_screen() {
  local got
  local screens="There is a screen on:\n\t411.hi-box-$_HI_KEEP_KEY\t(Detached)\n1 Socket in /run/screen.\n"
  got="$(_hi_kept_answer _HI_TEST_HAS=0)"
  [ "$got" = "0|tmux|" ] || _hi_because "tmux has it: $got" || return 1
  got="$(_hi_kept_answer _HI_TEST_ZELLIJ="hi-box-$_HI_KEEP_KEY [Created 3s ago] \n")"
  [ "$got" = "0|zellij|" ] ||
    _hi_because "zellij has it: $got" || return 1
  got="$(_hi_kept_answer _HI_TEST_SCREENS="$screens")"
  [ "$got" = "0|screen|411.hi-box-$_HI_KEEP_KEY" ] ||
    _hi_because "screen has it: $got" || return 1
  _hi_prints "1||" _hi_kept_answer
}

# a longer name that starts the same, and a session its multiplexer calls
# dead (screen) or exited (zellij, which would resurrect it), are not this
# target's
function test_kept_passes_over_a_dead_or_longer_named_session() {
  _hi_prints "1||" _hi_kept_answer _HI_TEST_SCREENS="\t7.hi-box-$_HI_KEEP_KEY\t(Dead ???)\n\t8.hi-box-${_HI_KEEP_KEY}0\t(Detached)\n" || return 1
  _hi_prints "1||" _hi_kept_answer _HI_TEST_ZELLIJ="hi-box-$_HI_KEEP_KEY [Created 1h ago] (EXITED - attach to resurrect)\nhi-box-${_HI_KEEP_KEY}0 [Created 2s ago] \n"
}

function test_keep_attaches_a_kept_session_and_stops() {
  local out
  out="$(_hi_keep_sh --pty "$_HI_WORKDIR/attach.log" "$(DOMAIN=box KEEP="" CMDARG="" _hi_keep_attach)
echo UNPACKED" _HI_TEST_HAS=0)"
  [[ "$out" == *"TMUX attach-session -t =hi-box-$_HI_KEEP_KEY"* ]] || _hi_because "no attach: $out" || return 1
  [[ "$out" == *"detached, the session on [box] is kept"* ]] || _hi_because "no note: $out" || return 1
  [[ "$out" != *UNPACKED* ]] || _hi_because "the script ran on past the attach" || return 1
  out="$(_hi_keep_sh --pty "$_HI_WORKDIR/attach.log" "$(DOMAIN=box KEEP="" CMDARG="" _hi_keep_attach)
echo UNPACKED" _HI_TEST_ZELLIJ="hi-box-$_HI_KEEP_KEY [Created 3s ago] \n")"
  [[ "$out" == *"ZELLIJ attach hi-box-$_HI_KEEP_KEY"* && "$out" == *"detached, the session"* && "$out" != *UNPACKED* ]] ||
    _hi_because "zellij: $out"
}

# without a terminal there is nothing to attach: the connect goes on
function test_keep_attach_needs_a_terminal() {
  local out
  out="$(_hi_keep_sh "$_HI_WORKDIR/notty.log" "$(DOMAIN=box KEEP="" CMDARG="" _hi_keep_attach)
echo UNPACKED" _HI_TEST_HAS=0)"
  [[ "$out" == *UNPACKED* && "$out" != *attach-session* ]] || _hi_why out
}

# the pane's variables ride as an env argv, and the multiplexer's own
# environment has lost the ones a child may not see (GLOSSARY: HI.47)
function test_keep_start_hands_the_pane_its_environment() {
  local log="$_HI_WORKDIR/start.log" out
  out="$(_hi_keep_sh --pty "$log" "$(_hi_keep_start_script)")"
  [[ "$out" == *"TMUX new-session -s hi-box-$_HI_KEEP_KEY env _HI_KEEP_MUX=tmux _HI_KEEP_NAME=hi-box-$_HI_KEEP_KEY _HI_HOME=$_HI_WORKDIR/t "* ]] ||
    _hi_because "no owner pane: $out" || return 1
  [[ "$out" == *" _HI_LOCAL_USER="*" _HI_CLEANUP=$_HI_WORKDIR/t "*" bash --rcfile $_HI_WORKDIR/t/say-hi/hi.bashrc -i"* ]] ||
    _hi_because "the argv lost a variable: $out" || return 1
  grep -qx "_HI_HOME=$_HI_WORKDIR/t" "$log.env" || _hi_because "the multiplexer lost \$_HI_HOME" || return 1
  ! grep -qE '^_HI_(LOCAL_USER|LOCAL_HOSTNAME|CLEANUP|TARGET_COLOR|KEEP_AS)=' "$log.env" ||
    _hi_because "the multiplexer kept: $(grep -E '^_HI_' "$log.env" | tr '\n' ' ')"
}

function test_keep_start_reads_the_carried_tmux_config() {
  local log="$_HI_WORKDIR/conf.log" out root="$_HI_WORKDIR/conftree"
  mkdir -p "$root/say-hi/config/tmux"
  : >"$root/say-hi/config/tmux/tmux.conf"
  out="$(_hi_keep_sh --pty "$log" "$(_hi_keep_start_script | sed "s|$_HI_WORKDIR/t/say-hi/config|$root/say-hi/config|")")"
  [[ "$out" == *"TMUX -f $root/say-hi/config/tmux/tmux.conf new-session -s hi-box-$_HI_KEEP_KEY env "* ]] || _hi_because "$out"
}

# zellij takes the pane's command from a layout: the same argv, each word a
# KDL string with its quotes and backslashes escaped, and the session started
# off the disk, a dropped client a detach, new panes on load.sh's launcher
function test_keep_start_writes_zellij_a_layout() {
  local log="$_HI_WORKDIR/zstart.log" out root="$_HI_WORKDIR/ztree" kdl
  mkdir -p "$root/say-hi"
  out="$(_hi_keep_zpty "$log" "$(_hi_keep_start_script "$root" | sed 's|_HI_CONNECT_PREFIX=" 1K"|_HI_CONNECT_PREFIX='"'"' a"b\\c'"'"'|')")"
  [[ "$out" == *"ZELLIJ -s hi-box-$_HI_KEEP_KEY -n $root/say-hi/hi.keep.kdl options --session-serialization false --on-force-close detach --default-shell $root/say-hi/hi.pane"$'\n'* ]] ||
    _hi_because "no session start: $out" || return 1
  kdl="$(cat "$log.kdl" 2>/dev/null)"
  [[ "$kdl" == *'pane command="env" close_on_exit=true {'*'args "_HI_KEEP_MUX=zellij" "_HI_KEEP_NAME=hi-box-'"$_HI_KEEP_KEY"'" "_HI_HOME='"$root"'" '* ]] ||
    _hi_because "the layout does not start the pane: $kdl" || return 1
  [[ "$kdl" == *' "_HI_CONNECT_PREFIX= a\"b\\c" '*' "bash" "--rcfile" "'"$root"'/say-hi/hi.bashrc" "-i"'* ]] ||
    _hi_because "the argv lost a word, or a quote: $kdl" || return 1
  [[ "$kdl" == *'plugin location="zellij:tab-bar"'*children*'plugin location="zellij:status-bar"'* ]] ||
    _hi_because "no bars in the layout: $kdl" || return 1
  ! grep -qE '^_HI_(LOCAL_USER|LOCAL_HOSTNAME|CLEANUP|ROOT|TARGET_COLOR)=' "$log.env" ||
    _hi_because "zellij kept: $(grep -E '^_HI_' "$log.env" | tr '\n' ' ')"
}

# a popup takes the first prompt's keys, so each is turned off - where this
# zellij's own help lists the option, since one that does not refuses to start
function test_keep_start_turns_off_the_zellij_popups_it_knows() {
  local log="$_HI_WORKDIR/zopts.log" out root="$_HI_WORKDIR/ztree"
  mkdir -p "$root/say-hi"
  out="$(_hi_keep_zpty "$log" "$(_hi_keep_start_script "$root")" _HI_TEST_ZOPTS='  --show-startup-tips <SHOW_STARTUP_TIPS>\n')"
  [[ "$out" == *"/hi.pane --show-startup-tips false"$'\n'* ]] || _hi_because "one known: $out" || return 1
  out="$(_hi_keep_zpty "$log" "$(_hi_keep_start_script "$root")" \
    _HI_TEST_ZOPTS='  --show-startup-tips <B>\n  --show-release-notes <B>\n')"
  [[ "$out" == *"/hi.pane --show-startup-tips false --show-release-notes false"$'\n'* ]] || _hi_because "both known: $out"
}

# a tmux before 2.1 takes no exact (=) target, so the session starts on the
# next multiplexer, and 2.1 itself is taken; a zellij before 0.40.1 has no
# list-clients, and with nothing after it the session holds its tree
function test_keep_start_passes_over_a_multiplexer_too_old() {
  local out
  out="$(_hi_keep_sh --pty "$_HI_WORKDIR/oldtmux.log" "$(_hi_keep_start_script)" _HI_TEST_TMUXV='tmux 2.0\n')"
  [[ "$out" == *"ZELLIJ -s hi-box-$_HI_KEEP_KEY "* && "$out" != *"TMUX new-session"* ]] || _hi_because "tmux 2.0: $out" || return 1
  out="$(_hi_keep_sh --pty "$_HI_WORKDIR/tmux21.log" "$(_hi_keep_start_script)" _HI_TEST_TMUXV='tmux 2.1\n')"
  [[ "$out" == *"TMUX new-session -s hi-box-$_HI_KEEP_KEY "* ]] || _hi_because "tmux 2.1: $out" || return 1
  mkdir -p "$_HI_WORKDIR/oldztree/say-hi"
  out="$(_hi_keep_zpty "$_HI_WORKDIR/oldzellij.log" "$(_hi_keep_start_script "$_HI_WORKDIR/oldztree")" _HI_TEST_ZELLIJV='zellij 0.39.2\n')"
  [[ "$out" != *"ZELLIJ -s"* && "$out" == *"BASH --rcfile"* ]] || _hi_because "zellij 0.39.2: $out"
}

function test_keep_start_reads_the_carried_zellij_config() {
  local log="$_HI_WORKDIR/zconf.log" out root="$_HI_WORKDIR/zconftree"
  mkdir -p "$root/say-hi/config/zellij"
  out="$(_hi_keep_zpty "$log" "$(_hi_keep_start_script "$root")")"
  [[ "$out" == *"ZELLIJ --config-dir $root/say-hi/config/zellij -s hi-box-$_HI_KEEP_KEY -n "* ]] || _hi_because "$out"
}

# no terminal: the plain handoff, and nothing said - the multiplexer is there
function test_keep_start_without_a_terminal_is_the_plain_handoff() {
  local out
  out="$(_hi_keep_sh "$_HI_WORKDIR/startnotty.log" "$(_hi_keep_start_script)")"
  [[ "$out" == *"BASH --rcfile $_HI_WORKDIR/t/say-hi/hi.bashrc -i"* && "$out" != *new-session* && "$out" != *"--keep needs"* ]] || _hi_why out
}

function test_keep_start_without_a_multiplexer_holds_the_tree() {
  local got log="$_HI_WORKDIR/nomux.log" out bare
  bare="$_HI_WORKDIR/keepbare"
  _hi_script "$bare/bash" '#!/bin/sh' 'printf '\''BASH %s hold=%s\n'\'' "$*" "${_HI_KEEP_HOLD:-}" >>"$_HI_TEST_LOG"'
  : >"$log"
  out="$(env _HI_TEST_LOG="$log" PATH="$bare:$(_hi_real_path keeptools sh sed awk date env)" \
    sh -c "$(_hi_keep_start_script)" </dev/null 2>&1)" || true
  [[ "$out" != *"needs tmux"* ]] || _hi_because "a target that holds the tree was told what it lacks: $out" || return 1
  grep -qx "BASH --rcfile $_HI_WORKDIR/t/say-hi/hi.bashrc -i hold=hi-box-$_HI_KEEP_KEY" "$log" || _hi_because "the session is not told to hold: $(cat "$log")" || return 1
  # ...and its bootstrap outlasts the hangup, so the session's exit decides
  got="$(_hi_keep_start_script)"
  [[ "$got" == *'export _HI_KEEP_HOLD="$_hi_kn" && trap : HUP'* ]] || _hi_because "the bootstrap does not outlast a hangup"
}

# _hi_keep_held_run <dir> [pty] - the take, as a connect named hi-box runs it
# with an empty tree of its own at <dir>/u.hi.new: what it settled on
function _hi_keep_held_run() {
  local script
  script="_hi_kn=hi-box
export _HI_HOME=$1/u.hi.new _HI_ROOT=$1/u.hi.new/say-hi
$(_hi_keep_held)
printf 'HELD=%s HOME=%s PWD=%s HOLD=%s\n' \"\$_hi_held\" \"\$_HI_HOME\" \"\$PWD\" \"\${_HI_KEEP_HOLD:-}\""
  # the fresh tree as the bootstrap makes it, the probes' directory beside it
  mkdir -p "$1/u.hi.new/say-hi" "$1/u.hi.new/hi.probes"
  if [ -n "${2:-}" ]; then
    python3 -c "$_HI_PTY_SPAWN" sh -c "$script" </dev/null 2>&1 | tr -d '\r'
  else
    sh -c "$script" </dev/null 2>&1
  fi
}

# _hi_keep_held_trees <dir> - a tree a drop left for hi-box, with the
# directory its shell was in, and one left for another name
function _hi_keep_held_trees() {
  local dead
  _hi_dead_pid dead
  mkdir -p "$1/u.hi.old/say-hi" "$1/u.hi.else/say-hi" "$1/where it was"
  printf '%s %s hi-box\n' "$$" "$dead" >"$1/u.hi.old/say-hi/hi.held"
  printf '%s\n' "$dead" >"$1/u.hi.old/say-hi/hi.pid"
  printf '%s\n' "$1/where it was" >"$1/u.hi.old/say-hi/hi.cwd"
  printf '%s %s hi-else\n' "$$" "$dead" >"$1/u.hi.else/say-hi/hi.held"
  printf '%s' "$dead"
}

# a connect at a terminal takes the tree a dropped session of its name left:
# its own empty one goes, the claim is its pid, the timer's is gone, and it
# starts where that session was, holding as it did
function test_keep_held_takes_the_tree_a_drop_left() {
  local got d="$_HI_WORKDIR/held" dead
  dead="$(_hi_keep_held_trees "$d")"
  _hi_prints "HELD=1 HOME=$d/u.hi.old PWD=$d/where it was HOLD=hi-box" _hi_keep_held_run "$d" pty || return 1
  [ ! -e "$d/u.hi.new" ] || _hi_because "its own empty tree is still there" || return 1
  [ ! -e "$d/u.hi.old/say-hi/hi.held" ] || _hi_because "the timer still claims the tree" || return 1
  got="$(cat "$d/u.hi.old/say-hi/hi.pid")"
  [ "$got" != "$dead" ] || _hi_because "the claim is still the dropped session's" || return 1
  [ -e "$d/u.hi.else/say-hi/hi.held" ] || _hi_because "a tree held under another name was taken"
}

# ...and with no terminal, or none of its name, it keeps the tree it made
function test_keep_held_leaves_a_tree_it_may_not_take() {
  local d="$_HI_WORKDIR/unheld"
  _hi_keep_held_trees "$d" >/dev/null
  _hi_prints "HELD= HOME=$d/u.hi.new PWD=$PWD HOLD=" _hi_keep_held_run "$d" || return 1
  [ -e "$d/u.hi.old/say-hi/hi.held" ] && [ -d "$d/u.hi.new/say-hi" ] || _hi_because "with no terminal, a tree moved"
}

function test_keep_end_kills_the_session_or_says_there_is_none() {
  local out
  out="$(_hi_keep_sh "$_HI_WORKDIR/end.log" "$(DOMAIN=box _hi_keep_end_script); echo RC=\$?" _HI_TEST_HAS=0)"
  [[ "$out" == *"TMUX kill-session -t =hi-box-$_HI_KEEP_KEY"* && "$out" == *RC=0* ]] || _hi_because "tmux: $out" || return 1
  out="$(_hi_keep_sh "$_HI_WORKDIR/end.log" "$(DOMAIN=box _hi_keep_end_script)" _HI_TEST_ZELLIJ="hi-box-$_HI_KEEP_KEY [Created 3s ago] \n")"
  [[ "$out" == *"ZELLIJ kill-session hi-box-$_HI_KEEP_KEY"* ]] || _hi_because "zellij: $out" || return 1
  out="$(_hi_keep_sh "$_HI_WORKDIR/end.log" "$(DOMAIN=box _hi_keep_end_script)" _HI_TEST_SCREENS="\t9.hi-box-$_HI_KEEP_KEY\t(Attached)\n")"
  [[ "$out" == *"SCREEN -S 9.hi-box-$_HI_KEEP_KEY -X quit"* ]] || _hi_because "screen: $out" || return 1
  out="$(_hi_keep_sh "$_HI_WORKDIR/end.log" "($(DOMAIN=box _hi_keep_end_script)); echo RC=\$?")"
  [[ "$out" == *RC=3* && "$out" != *kill-session* && "$out" != *quit* ]] || _hi_because "none: $out"
}

# with no session, a tree a drop left under the name is ended through its
# timer: hi.end beside the claim, and 0. mktemp answers in the case's own
# directory (_hi_keep_mktemp).
function test_keep_end_ends_a_held_tree_through_its_timer() {
  local d="$_HI_WORKDIR/endheld" out t path
  t="$d/u.hi.zzzzzz/say-hi"
  mkdir -p "$t"
  _hi_keep_mktemp "$d"
  path="$d/bin:$_HI_KEEP_SHIMS:$PATH"
  printf '1 1 %s\n' "hi-box-$_HI_KEEP_KEY" >"$t/hi.held"
  out="$(_hi_keep_sh "$_HI_WORKDIR/endheld.log" "($(DOMAIN=box _hi_keep_end_script)); echo RC=\$?" PATH="$path" _HI_TEST_TMP="$d")"
  [[ "$out" == *RC=0* ]] && [ -e "$t/hi.end" ] || _hi_because "a held tree: $out" || return 1
  rm -f "$t/hi.end"
  out="$(_hi_keep_sh "$_HI_WORKDIR/endheld.log" "($(DOMAIN=elsewhere _hi_keep_end_script)); echo RC=\$?" PATH="$path" _HI_TEST_TMP="$d")"
  [[ "$out" == *RC=3* ]] && [ ! -e "$t/hi.end" ] || _hi_because "another name's: $out"
}

# after the kill, a tree whose owner pane is dead goes with the session: the
# pane's exit hook may never have run. One the shell it was kept from still
# runs on is left, and the status is the kill's.
function test_keep_end_sweeps_the_tree_of_a_dead_owner_pane() {
  local d="$_HI_WORKDIR/endsweep" out dead path
  _hi_dead_pid dead
  mkdir -p "$d/u.hi.dead/say-hi" "$d/u.hi.outer/say-hi"
  _hi_keep_mktemp "$d"
  path="$d/bin:$_HI_KEEP_SHIMS:$PATH"
  printf '%s \n' "$dead" >"$d/u.hi.dead/say-hi/hi.kept"
  printf '%s %s\n' "$dead" "$$" >"$d/u.hi.outer/say-hi/hi.kept"
  out="$(_hi_keep_sh "$_HI_WORKDIR/endsweep.log" "($(DOMAIN=box _hi_keep_end_script)); echo RC=\$?" PATH="$path" _HI_TEST_TMP="$d" _HI_TEST_HAS=0)"
  [[ "$out" == *"TMUX kill-session -t =hi-box-$_HI_KEEP_KEY"* && "$out" == *RC=0* ]] || _hi_because "the kill: $out" || return 1
  [ ! -e "$d/u.hi.dead" ] || _hi_because "a dead pane's tree is still there: $out" || return 1
  [ -d "$d/u.hi.outer/say-hi" ] || _hi_because "a tree its outer shell still runs on was taken: $out"
}

# hi --end's own line and status: ssh's 3 is "none", and hi's 1
function test_keep_end_reports_what_the_target_answered() {
  local bin="$_HI_WORKDIR/endssh" out rc=0
  _hi_script "$bin/ssh" '#!/bin/sh' 'exit "${_HI_TEST_SSH_RC:-0}"'
  out="$(
    PATH="$bin:$PATH" DOMAIN=box SSHARGS=()
    _hi_keep_record rec && : >"$rec"
    _hi_keep_end 2>&1
    [ ! -e "$rec" ] || echo record-left
  )" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *"closed the kept session on [box]"* && "$out" != *record-left* ]] ||
    _hi_because "closed: $rc, $out" || return 1
  out="$(
    PATH="$bin:$PATH" DOMAIN=box SSHARGS=()
    export _HI_TEST_SSH_RC=3
    _hi_keep_record rec && : >"$rec"
    _hi_keep_end 2>&1 || rc=$?
    [ ! -e "$rec" ] || echo record-left
    exit "$rc"
  )" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"no kept session on [box]"* && "$out" != *record-left* ]] ||
    _hi_because "none: $rc, $out" || return 1
  # a target that did not answer has said nothing about its session
  out="$(
    PATH="$bin:$PATH" DOMAIN=box SSHARGS=()
    export _HI_TEST_SSH_RC=255
    _hi_keep_record rec && : >"$rec"
    _hi_keep_end 2>&1 || true
    [ ! -e "$rec" ] || echo record-left
  )"
  rm -f "$XDG_RUNTIME_DIR"/hi.kept.*
  [[ "$out" == *record-left* ]] || _hi_because "an unreachable target cost the client its record"
}

# --- the client's record and the retry (_hi_keep_connect) -------------------

# _hi_keep_connect_run <KEEP> <CMDARG> <at a terminal: 0|1> <call>... -
# _hi_keep_connect for target box, over a _say_hi that answers each call with
# the next <status>:<up>[:<seconds it ran>], the last one repeating. `sleep`
# moves the clock and nothing waits. Prints what was said, then one line:
# the status, the calls, whether the record is there, $_HI_SAID, and per call
# whether a session was expected (q: a quiet retry). For a `$( )`: it
# redefines _say_hi and sleep.
function _hi_keep_connect_run() {
  local tty="$3" calls=0 seen="" rc=0 rec
  local DOMAIN=box KEEP="$1" CMDARG="$2" _HI_SAID=0
  local -a SSHARGS=() script=("${@:4}")
  function _say_hi() {
    local s="${script[calls < ${#script[@]} ? calls : ${#script[@]} - 1]}" ran=0
    calls=$((calls + 1))
    seen="$seen${seen:+ }${_HI_KEEP_EXPECTED:-0}${_HI_KEEP_QUIET:+q}"
    case "$s" in *:*:*) ran="${s##*:}" s="${s%:*}" ;; esac
    SECONDS=$((SECONDS + ran))
    _HI_LINK_UP="${s#*:}"
    return "${s%%:*}"
  }
  function sleep() { SECONDS=$((SECONDS + $1)); }
  function _hi_keep_at_tty() { [ "$tty" = 1 ]; }
  function _hi_reset_terminal() { :; }
  _hi_keep_connect "$_HI_WORKDIR/connect.log" 2>&1 || rc=$?
  _hi_keep_record rec
  printf 'rc=%s calls=%s record=%s said=%s seen=%s\n' "$rc" "$calls" "$([ -e "$rec" ] && echo 1 || echo 0)" "$_HI_SAID" "$seen"
}

# the record follows the script's word: there after a connect that leaves a
# kept session, a keeping one's from the start, gone after one that leaves
# none; a command and --no-keep neither read nor write it
function test_keep_connect_keeps_the_record_by_the_script_s_status() {
  local out
  rm -f "$XDG_RUNTIME_DIR"/hi.kept.*
  out="$(_hi_keep_connect_run 1 '' 0 86:1)"
  [ "$out" = "rc=0 calls=1 record=1 said=0 seen=0" ] || _hi_because "a keeping connect, detached: $out" || return 1
  out="$(_hi_keep_connect_run '' '' 0 255:1)"
  [ "$out" = "rc=255 calls=1 record=1 said=0 seen=1" ] || _hi_because "a dropped link with no terminal: $out" || return 1
  out="$(_hi_keep_connect_run '' '' 0 0:1)"
  [ "$out" = "rc=0 calls=1 record=0 said=0 seen=1" ] || _hi_because "a session that closed: $out" || return 1
  out="$(_hi_keep_connect_run '' '' 0 86:1)"
  [ "$out" = "rc=0 calls=1 record=1 said=0 seen=0" ] || _hi_because "a session kept from inside: $out" || return 1
  out="$(_hi_keep_connect_run 1 'ls' 0 86:1)$(_hi_keep_connect_run 0 '' 0 0:1)"
  [ "$out" = "rc=86 calls=1 record=1 said=0 seen=0rc=0 calls=1 record=1 said=0 seen=0" ] ||
    _hi_because "a command, then --no-keep: $out" || return 1
  rm -f "$XDG_RUNTIME_DIR"/hi.kept.*
  out="$(_hi_keep_connect_run 1 '' 0 255:1)"
  [[ "$out" == *"rc=255 calls=1 record=1 said=0 seen=0" ]] || _hi_because "a keeping connect that dropped: $out"
  rm -f "$XDG_RUNTIME_DIR"/hi.kept.* || _hi_why out XDG_RUNTIME_DIR
}

# at a terminal, a multiplexer's pane or none, a session that drops with the
# record set is retried, quietly, until it is back
function test_keep_connect_retries_a_dropped_kept_session() {
  local out
  rm -f "$XDG_RUNTIME_DIR"/hi.kept.*
  out="$(_hi_keep_connect_run 1 '' 1 255:1:60 255:0 86:1)"
  [[ "$out" == *"hi: lost [box], where the session is kept for 24h until "*" - retrying for 5m, Ctrl+C stops"* ]] ||
    _hi_because "no word of the retry: $out" || return 1
  [[ "$out" == *"rc=0 calls=3 record=1 said=0 seen=0 1q 1q" ]] || _hi_because "back on the second retry: $out" || return 1
  # the line names how long the target keeps it, by $_HI_KEEP_TIMEOUT
  out="$(_HI_KEEP_TIMEOUT=90m _hi_keep_connect_run 1 '' 1 255:1:60 86:1)"
  [[ "$out" == *"is kept for 90m until "[0-9][0-9]:[0-9][0-9]" - retrying"* ]] || _hi_because "a set timeout: $out" || return 1
  out="$(_HI_KEEP_TIMEOUT=0 _hi_keep_connect_run 1 '' 1 255:1:60 86:1)"
  [[ "$out" == *"is kept - retrying"* ]] || _hi_because "a timeout of 0: $out" || return 1
  # ...as a target with no multiplexer reads it: 15m for a held directory,
  # and with 0 nothing is kept to speak of
  out="$(_HI_TARGET_MUX=0 _hi_keep_connect_run 1 '' 1 255:1:60 86:1)"
  [[ "$out" == *"is kept for 15m until "[0-9][0-9]:[0-9][0-9]" - retrying"* ]] || _hi_because "no multiplexer there: $out" || return 1
  out="$(_HI_TARGET_MUX=0 _HI_HOLD_TIMEOUT=0 _hi_keep_connect_run 1 '' 1 255:1:60 86:1)"
  [[ "$out" == *"hi: lost [box] - retrying"* ]] || _hi_because "nothing held: $out" || return 1
  # at a terminal each wait is a line of five dots, a second apart
  out="$(
    function _hi_keep_live() { :; }
    _hi_keep_connect_run 1 '' 1 255:1:60 255:0 86:1
  )"
  local dots="${out//[^.$'\r']/}"
  [ "$dots" = $'\r.....\r.....' ] || _hi_because "no dots: $(printf '%q' "$out")" || return 1
  [[ "$out" == *"rc=0 calls=3 "* ]] || _hi_because "the dots cost a try: $out" || return 1
  # ...and what does not retry: no terminal, a target never reached, a
  # connect with no record, a window of 0
  out="$(_hi_keep_connect_run '' '' 0 255:1:60 86:1)"
  [[ "$out" == *" calls=1 "* && "$out" != *retrying* ]] || _hi_because "with no terminal: $out" || return 1
  out="$(_hi_keep_connect_run '' '' 1 255:0 86:1)"
  [[ "$out" == *" calls=1 "* && "$out" != *retrying* ]] || _hi_because "a target never reached: $out" || return 1
  out="$(_HI_KEEP_RETRY=0 _hi_keep_connect_run '' '' 1 255:1:60 86:1)"
  [[ "$out" == *" calls=1 "* && "$out" != *retrying* ]] || _hi_because "a window of 0: $out" || return 1
  rm -f "$XDG_RUNTIME_DIR"/hi.kept.*
  out="$(_hi_keep_connect_run '' '' 1 255:1:60 86:1)"
  [[ "$out" == *" calls=1 record=0 "* && "$out" != *retrying* ]] || _hi_because "no record: $out"
}

# the window is $_HI_KEEP_RETRY from the drop, and its end is said once; a
# retry that gets in and drops at once does not start it again
function test_keep_connect_gives_up_after_the_window() {
  local out
  rm -f "$XDG_RUNTIME_DIR"/hi.kept.*
  out="$(_HI_KEEP_RETRY=12 _hi_keep_connect_run 1 '' 1 255:1:60 255:0)"
  [[ "$out" == *"retrying for 12,"*"hi: [box] did not come back in 12; a later hi to it reattaches the session it kept"* ]] ||
    _hi_because "no word at the window's end: $out" || return 1
  [[ "$out" == *"rc=255 calls=4 record=1 said=1 seen=0 1q 1q 1q" ]] || _hi_because "three retries in 12s: $out" || return 1
  out="$(_HI_KEEP_RETRY=12 _hi_keep_connect_run 1 '' 1 255:1:60 255:1:0)"
  [[ "$out" == *"rc=255 calls=4 "* ]] || _hi_because "a retry that dropped at once restarted the window: $out" || return 1
  out="$(_HI_KEEP_RETRY=soon _hi_keep_connect_run 1 '' 1 255:1:60 86:1)"
  [[ "$out" == *"retrying for 5m,"* ]] || _hi_because "a window hi cannot read: $out"
  rm -f "$XDG_RUNTIME_DIR"/hi.kept.* || _hi_why out XDG_RUNTIME_DIR
}

# a connect that keeps, or comes back to a kept session, asks ssh for a
# keepalive where the config sets no interval: none over one the config has,
# none for a plain connect, none from an ssh that does not answer -G
function test_keep_alive_is_asked_where_the_config_sets_none() {
  local out
  out="$(_hi_keep_alive_run 1 '' 'user x' 'serveraliveinterval 0' 'port 22')"
  [ "$out" = "-o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=3" ] || _hi_because "a keeping connect: $out" || return 1
  out="$(_HI_KEEP_EXPECTED=1 _hi_keep_alive_run '' '' 'serveraliveinterval 0')"
  [[ "$out" == *"ServerAliveInterval=15"* ]] || _hi_because "a connect back to a kept session: $out" || return 1
  out="$(_hi_keep_alive_run 1 '' 'serveraliveinterval 60')$(_hi_keep_alive_run '' '' 'serveraliveinterval 0')"
  out="$out$(_hi_keep_alive_run 1 'ls' 'serveraliveinterval 0')$(_hi_keep_alive_run 1 '')"
  [[ "$out" != *ServerAlive* ]] || _hi_because "asked where it should not be: $out"
}

# _hi_keep_alive_run <KEEP> <CMDARG> [line of ssh -G...] - the caller's
# options after _hi_keep_alive, over an ssh that answers -G with the lines
function _hi_keep_alive_run() {
  local DOMAIN=box KEEP="$1" CMDARG="$2"
  local -a SSHARGS=() retry=(-o ConnectTimeout=10) lines=("${@:3}")
  function ssh() { [ "${#lines[@]}" -gt 0 ] && printf '%s\n' "${lines[@]}"; }
  _hi_keep_alive
  printf '%s' "${retry[*]}"
}

# --- hi --keep typed in a session (_hi_keep_here) ---------------------------

# _hi_keep_here_tree <name> - a session's tree as load.sh leaves it for
# _hi_keep_here: no scripts/, and hi.keep, with one value a shell would split
# or expand
function _hi_keep_here_tree() {
  local t="$_HI_WORKDIR/$1"
  mkdir -p "$t/say-hi/config"
  ln -sfn "$_HI_ROOT/common" "$t/say-hi/common"
  printf '%s\n' '_HI_KEEP_AS=box' '_HI_TARGET_COLOR=sal mon$HOME' '_HI_LOCAL_USER=me' "_HI_ROOT=$t/say-hi" \
    "_HI_CLEANUP=$t" '_HI_CONNECT_PREFIX= 1K' '_HI_KEEP_OUTER=4242' >"$t/say-hi/hi.keep"
  printf '%s' "$t"
}

# _hi_keep_here_run <log> <tree> [NAME=value...] - `hi --keep` as a session
# types it, on a terminal; prints what hi said, then the log. hi hands the
# multiplexer a child's environment, with none of the shims' $_HI_TEST_*, so
# each stand-in is wrapped with its own: the log, and the pairs named so.
# $_HI_KEEP_HERE_SHIMS is the directory wrapped, _hi_keep_shims' by default.
_HI_KEEP_HERE_SHIMS=""
function _hi_keep_here_run() {
  local log="$1" t="$2" wrap="$_HI_WORKDIR/herewrap" shims tool pair baked
  local -a rest=()
  shift 2
  shims="${_HI_KEEP_HERE_SHIMS:-$_HI_KEEP_SHIMS}"
  printf -v baked 'export _HI_TEST_LOG=%q\n' "$log"
  for pair in "$@"; do
    case "$pair" in
    _HI_TEST_*) printf -v baked '%sexport %s=%q\n' "$baked" "${pair%%=*}" "${pair#*=}" ;;
    *) rest+=("$pair") ;;
    esac
  done
  mkdir -p "$wrap"
  for tool in tmux zellij screen; do
    printf '#!/bin/sh\n%sexec %q "$@"\n' "$baked" "$shims/$tool" >"$wrap/$tool"
    chmod +x "$wrap/$tool"
  done
  : >"$log"
  env -u TMUX -u ZELLIJ -u STY PATH="$wrap:$PATH" _HI_HOME="$t" _HI_ROOT="$t/say-hi" \
    _HI_CONFIG_DIR="$t/say-hi/config" _HI_REMOTE_SESSION=1 ${rest[@]+"${rest[@]}"} \
    python3 -c "$_HI_PTY_SPAWN" "$BASH" -c 'source "$1"; _hi_keep_here' _ "$_HI_LAUNCHER" </dev/null 2>&1 || true
  cat "$log"
}

# the owner pane is started under the name the client looks for, with the
# variables load.sh left, each one word; the marker is the pane's claim, and
# with no session left when the multiplexer returns it is taken back
function test_keep_here_starts_the_owner_pane_from_the_session_s_file() {
  local log="$_HI_WORKDIR/here.log" t out
  t="$(_hi_keep_here_tree here)"
  out="$(_hi_keep_here_run "$log" "$t")"
  [[ "$out" == *"TMUX new-session -s hi-box-$_HI_KEEP_KEY env _HI_KEEP_MUX=tmux _HI_KEEP_NAME=hi-box-$_HI_KEEP_KEY _HI_HOME=$t _HI_CONFIG_DIR=$t/say-hi/config _HI_TARGET_COLOR=sal mon\$HOME _HI_LOCAL_USER=me _HI_ROOT=$t/say-hi _HI_CLEANUP=$t _HI_CONNECT_PREFIX= 1K _HI_KEEP_OUTER=4242 bash --rcfile $t/say-hi/hi.bashrc -i"* ]] ||
    _hi_because "no owner pane: $out" || return 1
  # the multiplexer's own environment is a session child's and no more: the
  # launcher's fifty-odd paths stay behind with the client's verdicts
  ! grep -E '^_HI_' "$log.env" | grep -vE '^_HI_(HOME|ROOT|CONFIG_DIR|SITE_DIR|REMOTE_SESSION|SESSION_RC|TARGETS_TTL|PROBE_TIMEOUT|TEST_[A-Z]*)=' >/dev/null ||
    _hi_because "the multiplexer kept: $(grep -E '^_HI_' "$log.env" | cut -d= -f1 | tr '\n' ' ')" || return 1
  [ ! -e "$t/say-hi/hi.kept" ] || _hi_because "the marker outlived a session that is not there"
}

# ...and stays while the session does: this session's exit leaves the tree
function test_keep_here_leaves_the_marker_while_the_session_lives() {
  local log="$_HI_WORKDIR/herekept.log" t out
  t="$(_hi_keep_here_tree herekept)"
  # a tmux stand-in with no session until it is asked to start one
  mkdir -p "$_HI_WORKDIR/herekeptbin"
  cp "$_HI_KEEP_SHIMS/zellij" "$_HI_KEEP_SHIMS/screen" "$_HI_WORKDIR/herekeptbin/"
  _hi_script "$_HI_WORKDIR/herekeptbin/tmux" <<'SHIM'
#!/bin/sh
printf 'TMUX %s\n' "$*" >>"$_HI_TEST_LOG"
case "$1" in
has-session) [ -e "$_HI_TEST_LOG.started" ] ;;
new-session) : >"$_HI_TEST_LOG.started" ;;
esac
SHIM
  rm -f "$log.started"
  out="$(_HI_KEEP_HERE_SHIMS="$_HI_WORKDIR/herekeptbin" _hi_keep_here_run "$log" "$t")"
  [[ "$out" == *"TMUX new-session -s hi-box-$_HI_KEEP_KEY env "* ]] || _hi_because "no start: $out" || return 1
  [ -e "$t/say-hi/hi.kept" ] || _hi_because "no marker beside a live session" || return 1
  [[ "$out" == *" hi: detached, the session on [box] is kept"* ]] || _hi_because "no note on the way back: $out"
}

# a session of that name already kept here (another client's) is attached,
# and this session's tree is not claimed for it
function test_keep_here_attaches_a_session_already_kept() {
  local log="$_HI_WORKDIR/hereatt.log" t out
  t="$(_hi_keep_here_tree hereatt)"
  out="$(_hi_keep_here_run "$log" "$t" _HI_TEST_HAS=0)"
  [[ "$out" == *"TMUX attach-session -t =hi-box-$_HI_KEEP_KEY"* && "$out" != *new-session* ]] || _hi_because "$out" || return 1
  [ ! -e "$t/say-hi/hi.kept" ] || _hi_because "the tree was claimed for a session it does not hold"
}

# a multiplexer typed bare in a session names itself to `hi --keep`, and the
# start takes that one of the three over the first on PATH
function test_keep_here_starts_the_multiplexer_that_was_typed() {
  local log="$_HI_WORKDIR/herewith.log" t out
  t="$(_hi_keep_here_tree herewith)"
  out="$(_hi_keep_here_run "$log" "$t" _HI_KEEP_WITH=screen)"
  [[ "$out" == *"SCREEN -S hi-box-$_HI_KEEP_KEY env "* && "$out" != *"TMUX new-session"* ]] || _hi_because "screen typed: $out" || return 1
  rm -f "$t/say-hi/hi.kept"
  out="$(_hi_keep_here_run "$log" "$t" _HI_KEEP_WITH='tmux; touch x')"
  [[ "$out" == *"TMUX new-session -s hi-box-$_HI_KEEP_KEY env "* ]] || _hi_because "a word that is none of the three: $out"
}

# _hi_mux_alias_tree - a session's tree for common/mux.sh, whose tools and
# hi.sh say what they were run with; prints the tree. mux.sh is a link, not
# a copy: it takes its tree off $0 either way, and bashcov files a link's
# hits under the repo's file where a copy's are dropped.
function _hi_mux_alias_tree() {
  local t="$_HI_WORKDIR/muxalias" bin
  mkdir -p "$t/say-hi/common" "$t/say-hi/config/tmux" "$t/bin"
  ln -sfn "$_HI_ROOT/common/mux.sh" "$t/say-hi/common/mux.sh"
  : >"$t/say-hi/config/tmux/tmux.conf"
  for bin in tmux screen zellij; do
    printf '#!/bin/sh\nprintf "%%s\\n" "%s $*"\n' "$bin" >"$t/bin/$bin"
  done
  # shellcheck disable=SC2016 # the stub's sh expands it
  printf '#!/bin/sh\nprintf "%%s\\n" "HI $* with=$_HI_KEEP_WITH"\n' >"$t/say-hi/hi.sh"
  chmod +x "$t/bin/tmux" "$t/bin/screen" "$t/bin/zellij" "$t/say-hi/hi.sh"
  printf "_HI_KEEP_AS=box\n" >"$t/say-hi/hi.keep"
  printf '%s' "$t"
}

# common/mux.sh, what the three are aliased to in a session: with words of
# its own, or with no terminal, it is the tool itself, on the config hi
# carried where one rode
function test_mux_alias_passes_a_multiplexer_with_words_through() {
  local t out
  t="$(_hi_mux_alias_tree)"
  out="$(env -u TMUX -u ZELLIJ -u STY -u _HI_CONFIG_DIR PATH="$t/bin:$PATH" sh "$t/say-hi/common/mux.sh" tmux new -s work </dev/null)"
  [ "$out" = "tmux -f $t/say-hi/config/tmux/tmux.conf new -s work" ] || _hi_because "with words: $out" || return 1
  out="$(env -u TMUX -u ZELLIJ -u STY PATH="$t/bin:$PATH" sh "$t/say-hi/common/mux.sh" screen </dev/null)"
  [ "$out" = "screen " ] || _hi_because "bare, with no terminal: $out" || return 1
  # ...the session's own $_HI_CONFIG_DIR where it has one
  mkdir -p "$t/elsewhere/zellij"
  : >"$t/elsewhere/screenrc"
  out="$(env -u TMUX -u ZELLIJ -u STY PATH="$t/bin:$PATH" _HI_CONFIG_DIR="$t/elsewhere" sh "$t/say-hi/common/mux.sh" screen -ls </dev/null)"
  out="$out|$(env -u TMUX -u ZELLIJ -u STY PATH="$t/bin:$PATH" _HI_CONFIG_DIR="$t/elsewhere" sh "$t/say-hi/common/mux.sh" zellij ls </dev/null)"
  [ "$out" = "screen -c $t/elsewhere/screenrc -ls|zellij --config-dir $t/elsewhere/zellij ls" ] || _hi_because "the session's config dir: $out"
}

# _hi_mux_bare <tree> <reply> <tool> [NAME=VALUE...] - the tool typed bare at
# a terminal, outside a multiplexer, with <reply> typed ahead to the ask
function _hi_mux_bare() {
  local t="$1" reply="$2" tool="$3"
  shift 3
  printf '%s\n' "$reply" | env -u TMUX -u ZELLIJ -u STY -u _HI_CONFIG_DIR "$@" PATH="$t/bin:$PATH" \
    python3 -c "$_HI_PTY_SPAWN" sh "$t/say-hi/common/mux.sh" "$tool" 2>&1 || true
}

# ...and bare, at a terminal, outside a multiplexer, with hi.keep, it asks,
# naming the target, what stays and whose shell the panes get, and a y is
# `hi --keep` in that tool; anything else starts nothing and names the plain
# tool. Inside a multiplexer it is the tool, unasked; with no hi.keep it asks
# whether to open the machine's own shell, and a y is the tool
function test_mux_alias_keeps_a_bare_multiplexer() {
  local t out
  t="$(_hi_mux_alias_tree)"
  out="$(_hi_mux_bare "$t" y screen)"
  [[ "$out" == *"screen here keeps this session on [box]"*"[y/N]"*"HI --keep with=screen"* ]] || _hi_because "bare, at a terminal, y: $out" || return 1
  out="$(_hi_mux_bare "$t" '' screen)"
  [[ "$out" == *"[y/N]"*"not kept - screen with words after it (screen -S work)"* && "$out" != *"HI --keep"* && "$out" != *$'\nscreen '* ]] ||
    _hi_because "bare, at a terminal, Enter: $out" || return 1
  out="$(printf 'y\n' | env -u ZELLIJ -u STY TMUX=/tmp/tmux-1/default,1,0 PATH="$t/bin:$PATH" python3 -c "$_HI_PTY_SPAWN" sh "$t/say-hi/common/mux.sh" zellij 2>&1)"
  [[ "$out" == *"zellij "* && "$out" != *"HI --keep"* && "$out" != *"[y/N]"* ]] || _hi_because "inside a multiplexer: $out" || return 1
  rm -f "$t/say-hi/hi.keep"
  out="$(_hi_mux_bare "$t" y tmux)"
  [[ "$out" == *"tmux here opens this machine's own shell in its panes"*"tmux -f $t/say-hi/config/tmux/tmux.conf"* && "$out" != *"HI --keep"* ]] ||
    _hi_because "a session that cannot be kept, y: $out" || return 1
  out="$(_hi_mux_bare "$t" n tmux)"
  [[ "$out" == *"own shell"* && "$out" != *"tmux -f"* ]] || _hi_because "a session that cannot be kept, n: $out" || return 1
  # ...and one with words is not asked
  out="$(env -u TMUX -u ZELLIJ -u STY -u _HI_CONFIG_DIR PATH="$t/bin:$PATH" python3 -c "$_HI_PTY_SPAWN" sh "$t/say-hi/common/mux.sh" tmux ls </dev/null 2>&1)"
  [[ "$out" != *"own shell"* && "$out" != *"[y/N]"* ]] || _hi_because "asked of a multiplexer with words: $out"
}

# what cannot be kept says why: no file (a container's session, --no-keep,
# an owner pane), a multiplexer already around it, no terminal; with none to
# start the session holds its tree instead, unless its window is 0
function test_keep_here_refuses_what_it_cannot_keep() {
  local got log="$_HI_WORKDIR/hereno.log" t out bare="$_HI_WORKDIR/herebare"
  t="$(_hi_keep_here_tree hereno)"
  out="$(_hi_keep_here_run "$log" "$t" TMUX=/tmp/tmux-1/default,1,0)"
  [[ "$out" == *"already inside a multiplexer here"* && "$out" != *new-session* ]] || _hi_because "nested: $out" || return 1
  mkdir -p "$bare"
  out="$(_hi_keep_here_run "$log" "$t" PATH="$bare:$(_hi_real_path heretools sh bash sed awk date env grep cat mkdir python3 dirname uname tr)")"
  got="$(cat "$t/say-hi/hi.hold" 2>/dev/null)"
  [[ "$out" == *"a dropped link leaves this session's files for 15m, and hi box comes back"* ]] &&
    [ "$got" = "hi-box-$_HI_KEEP_KEY" ] &&
    [ -s "$t/say-hi/hi.cwd" ] ||
    _hi_because "no multiplexer, so the tree is held: $out" || return 1
  rm -f "$t/say-hi/hi.hold" "$t/say-hi/hi.cwd"
  out="$(_hi_keep_here_run "$log" "$t" _HI_HOLD_TIMEOUT=0 PATH="$bare:$(_hi_real_path heretools sh bash sed awk date env grep cat mkdir python3 dirname uname tr)")"
  [[ "$out" == *"--keep needs tmux, zellij, or screen on this machine, or a _HI_HOLD_TIMEOUT over 0"* ]] && [ ! -e "$t/say-hi/hi.hold" ] ||
    _hi_because "no multiplexer and no window: $out" || return 1
  out="$(env -u TMUX -u ZELLIJ -u STY PATH="$_HI_KEEP_SHIMS:$PATH" _HI_HOME="$t" _HI_ROOT="$t/say-hi" \
    _HI_CONFIG_DIR="$t/say-hi/config" _HI_REMOTE_SESSION=1 "$BASH" -c 'source "$1"; _hi_keep_here' _ "$_HI_LAUNCHER" </dev/null 2>&1)" || true
  [[ "$out" == *"--keep needs a terminal"* ]] || _hi_because "no terminal: $out" || return 1
  rm -f "$t/say-hi/hi.keep"
  out="$(_hi_keep_here_run "$log" "$t")"
  [[ "$out" == *"nothing to keep here"* && "$out" != *new-session* ]] || _hi_because "no file: $out"
}

# `hi --keep` with no target is this in a session, and no target anywhere else
function test_keep_alone_is_a_session_s_and_an_error_elsewhere() {
  local out rc=0
  out="$(
    _HI_REMOTE_SESSION=1 _hi_parse --keep 2>&1
    printf 'DOMAIN=[%s] KEEP=%s' "${DOMAIN:-}" "${KEEP:-}"
  )" || rc=$?
  [ "$rc" -eq 0 ] && [ "$out" = "DOMAIN=[] KEEP=1" ] || _hi_because "in a session: $rc, $out" || return 1
  rc=0
  out="$( (_HI_REMOTE_SESSION=0 _hi_parse --keep 2>&1 >/dev/null) )" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"no target to connect to"* ]] || _hi_because "at home: $rc, $out" || return 1
  rc=0
  out="$( (_HI_REMOTE_SESSION=1 _hi_parse --end 2>&1 >/dev/null) )" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"no target to connect to"* ]] || _hi_because "--end alone: $rc, $out"
}

# a hostile target name is one quoted word wherever the scripts name it
function test_keep_scripts_quote_the_target() {
  local out mean='a$(id)b'\''c'
  out="$(DOMAIN="$mean" KEEP=1 CMDARG="" _hi_keep_attach)$(DOMAIN="$mean" KEEP=1 CMDARG="" _hi_keep_start)"
  [[ "$out" == *"'a\$(id)b'\\''c'"* && "$out" == *"_hi_kn='hi-a--id-b-c-$_HI_KEEP_KEY'"* ]] || _hi_why out
}

function run_hi_keep_tests() {
  _hi_workdir hikeeptest
  _hi_suite_begin
  _HI_KEEP_SHIMS="$(_hi_keep_shims)"
  _hi_h1 "Testing hi.sh: the kept session"
  _hi_h2 "Testing: --keep, --no-keep and --end in _hi_parse"
  _hi_check "The flags set KEEP and END, the last of the pair winning" test_keep_flags_set_keep_ahead_of_the_target
  _hi_check "After the target each is refused by name" test_keep_flags_after_the_target_are_refused
  _hi_check "Every session reattaches; --keep or _HI_KEEP=1 starts" test_keep_verdicts_follow_the_flags_and_the_setting
  _hi_h2 "Testing: what a connect carries"
  _hi_check "The reattach rides ahead of the unpack" test_keep_reattach_rides_ahead_of_the_unpack
  _hi_check "A command and --no-keep carry neither block" test_keep_leaves_a_command_and_no_keep_alone
  _hi_check "Switched off, a connect carries none of it and the flags are refused" test_keep_switched_off_sends_none_of_it
  _hi_check "A tree without keep.sh runs on the stand-ins" test_a_tree_without_keep_sh_runs_on_the_stand_ins
  _hi_check "The next connect removes a dead owner pane's tree" test_keep_sweep_removes_the_tree_of_a_dead_owner_pane
  _hi_check "...and hi --end's sweep, the session it ended, live pane and all" test_keep_sweep_takes_the_session_hi_end_ended
  _hi_check "_hi_mux_kill ends each multiplexer's session its own way" test_mux_kill_spells_each_tool_s_kill
  _hi_check_capable pty "The script ends 86 off a session still kept" test_keep_script_ends_86_off_a_kept_session
  _hi_check "...0 where it leaves none, and says one is gone" test_keep_script_says_how_it_ends_and_what_is_gone
  _hi_check "A keepalive is asked for where the ssh config sets none" test_keep_alive_is_asked_where_the_config_sets_none
  _hi_check "The client's record follows the script's status" test_keep_connect_keeps_the_record_by_the_script_s_status
  _hi_check "In a multiplexer's pane a dropped kept session is retried" test_keep_connect_retries_a_dropped_kept_session
  _hi_check "...for _HI_KEEP_RETRY, then said to be out of reach" test_keep_connect_gives_up_after_the_window
  _hi_check "A keeping connect guards the trap and starts the pane" test_keep_start_guards_the_trap_and_starts_the_owner_pane
  _hi_check "A hostile target name stays one quoted word" test_keep_scripts_quote_the_target
  _hi_h2 "Testing: the scripts, under sh"
  _hi_check "_hi_kept asks tmux, then zellij, then screen" test_kept_asks_tmux_then_zellij_then_screen
  _hi_check "...and passes over a dead, exited, or longer-named session" test_kept_passes_over_a_dead_or_longer_named_session
  _hi_check_capable pty "A kept session is attached and the script stops" test_keep_attaches_a_kept_session_and_stops
  _hi_check "...only with a terminal" test_keep_attach_needs_a_terminal
  _hi_check_capable pty "The pane gets its variables, the multiplexer does not" test_keep_start_hands_the_pane_its_environment
  _hi_check_capable pty "tmux reads the config hi carried" test_keep_start_reads_the_carried_tmux_config
  _hi_check_capable pty "zellij gets the pane's argv as a layout, quoted" test_keep_start_writes_zellij_a_layout
  _hi_check_capable pty "...with the popups this zellij knows turned off" test_keep_start_turns_off_the_zellij_popups_it_knows
  _hi_check_capable pty "...under the config hi carried" test_keep_start_reads_the_carried_zellij_config
  _hi_check_capable pty "A tmux before 2.1 or a zellij before 0.40.1 gives way to the next" test_keep_start_passes_over_a_multiplexer_too_old
  _hi_check "No terminal: the plain handoff" test_keep_start_without_a_terminal_is_the_plain_handoff
  _hi_check "No multiplexer: the plain handoff, told to hold its tree" test_keep_start_without_a_multiplexer_holds_the_tree
  _hi_check_capable pty "A connect takes the tree a drop left under its name" test_keep_held_takes_the_tree_a_drop_left
  _hi_check "...and not with no terminal" test_keep_held_leaves_a_tree_it_may_not_take
  _hi_check "--end kills the session, or exits 3 with none" test_keep_end_kills_the_session_or_says_there_is_none
  _hi_check "...and ends a held tree through its timer" test_keep_end_ends_a_held_tree_through_its_timer
  _hi_check "...and sweeps the tree of a dead owner pane" test_keep_end_sweeps_the_tree_of_a_dead_owner_pane
  _hi_check "...which hi --end reports, exiting 1" test_keep_end_reports_what_the_target_answered
  _hi_h2 "Testing: hi --keep typed in a session"
  _hi_check "--keep alone is a session's; elsewhere, no target" test_keep_alone_is_a_session_s_and_an_error_elsewhere
  _hi_check_capable pty "The owner pane starts from the session's own file" test_keep_here_starts_the_owner_pane_from_the_session_s_file
  _hi_check_capable pty "...its marker staying while the session lives" test_keep_here_leaves_the_marker_while_the_session_lives
  _hi_check_capable pty "A session already kept there is attached, unclaimed" test_keep_here_attaches_a_session_already_kept
  _hi_check_capable pty "What cannot be kept says why" test_keep_here_refuses_what_it_cannot_keep
  _hi_check_capable pty "...the multiplexer that was typed is the one started" test_keep_here_starts_the_multiplexer_that_was_typed
  _hi_check "A multiplexer's alias passes one with words through" test_mux_alias_passes_a_multiplexer_with_words_through
  _hi_check_capable pty "...and keeps a bare one, where the session can be kept" test_mux_alias_keeps_a_bare_multiplexer
  _hi_suite_end "hi.sh (kept session)"
}
run_hi_keep_tests
