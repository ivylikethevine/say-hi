#!/usr/bin/env bash
# Unit tests for what a process started from an interactive hi shell inherits:
# core.sh's _HI_CHILD_ENV roster and _hi_unexport, the fish mirror of both in
# common/config.fish, and the session rc lines load.sh writes so that a nested
# shell on a target reads the client's verdicts from a file rather than from
# its environment. The contract under test is that `env | grep ^_HI_` in a
# child of a hi shell shows the roster and nothing else - the ~60 names
# paths.sh has to `export` (its four-shell dialect has no other assignment)
# stay shell variables and stop at the shell.
#
# GLOSSARY: HI.47 + HI.34
# shellcheck disable=SC2329
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

# _hi_child_env <shell> <rc> - `env | grep ^_HI_` in a child of <shell> after
# it sourced <rc>, names only, sorted. $HOME and the overlay point at the
# workdir so nothing of the user's is read.
function _hi_child_env() {
  HOME="$_HI_WORKDIR/home" env -u _HI_CLEANUP "$1" -c "source $2; env" 2>/dev/null |
    grep -o '^_HI_[A-Za-z0-9_]*' | sort
}

# Every name a child sees is in the roster; the roster is the ceiling, not a
# target, since an unset knob (_HI_TARGETS_TTL etc.) is rightly absent.
function _hi_env_within_roster() {
  local shell="$1" rc="$2" n stray=""
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    case " ${_HI_CHILD_ENV[*]} " in
    *" $n "*) ;;
    *) stray="$stray $n" ;;
    esac
  done < <(_hi_child_env "$shell" "$rc")
  [ -z "$stray" ] || _hi_because "$shell child inherits:$stray"
}

# The value has to survive the flip: the header's clock reads
# $_HI_HUMAN_CENTRIC_DATE on every render, and the prompt the colour memos. One body
# for all three shells - the shell and its rc are the only difference - run
# through _hi_check_eq so a failure prints want and got alike.
function _hi_shell_keeps_values() { # <shell> <rc>
  HOME="$_HI_WORKDIR/home" "$1" -c "source $2; printf '%s|%s' \"\$_HI_ROOT\" \"\$_HI_HUMAN_CENTRIC_DATE\"" 2>/dev/null
}

# The roster is what the child gets, so a name in it must still be exported
# after the flip - the loop's exception list, tested from the other side.
function test_bash_child_still_sees_the_roster() {
  local out
  out="$(_hi_child_env bash "$_HI_BASHRC")"
  if ! printf '%s\n' "$out" | grep -x _HI_HOME >/dev/null || ! printf '%s\n' "$out" | grep -x _HI_CONFIG_DIR >/dev/null; then
    _hi_because "roster names missing from: ${out//$'\n'/ }"
  fi
}

# A session value fish holds as a plain global reaches the bash it shells
# out to for the header and the colours, and only that bash: __hi_bash's
# function-scoped export must not leak the name into the environment after.
function test_fish_bridge_passes_session_values_without_exporting_them() {
  local out
  # shellcheck disable=SC2153 # _HI_FISH_CONFIG is paths.sh's, not a typo of _HI_SSH_CONFIG
  out="$(HOME="$_HI_WORKDIR/home" fish -c "set -g _HI_LOCAL_USER bridged; source $_HI_FISH_CONFIG; __hi_bash 'printf %s \"\$_HI_LOCAL_USER\"'; printf '|'; env | grep -c '^_HI_LOCAL_USER=' || true" 2>/dev/null)"
  [ "$out" = "bridged|0" ] || _hi_because "got: $out (want bridged|0)"
}

# config.fish carries hand-written mirrors of both rosters; this is their
# whole-list drift guard, on paths_test.sh's toggle-mirror precedent.
function _hi_fish_list() {
  awk -v name="$1" '$0 ~ "^set -g " name " " {p=1} p{print; if ($0 !~ /\\$/) exit}' \
    "$_HI_ROOT/common/config.fish" | grep -oE '_HI_[A-Z0-9_]+' | grep -vx "$1"
}

# _hi_fish_mirror_is <array> - config.fish's copy of core.sh's <array>, name for name
function _hi_fish_mirror_is() {
  local ref="$1[*]" fish_list
  fish_list="$(_hi_fish_list "$1")"
  fish_list="${fish_list//$'\n'/ }"
  [ "$fish_list" = "${!ref}" ] || _hi_because "config.fish: [$fish_list], core.sh: [${!ref}]"
}

# hi.sh's _hi_session_env is the list of what the client exports into a
# session; core.sh's _HI_SESSION_VARS is what load.sh re-homes into the
# session rc. A name added to one and not the other is a value a nested shell
# silently loses, so the two are pinned. NO_COLOR is not hi's name and is
# left where it is.
function test_session_env_names_match_the_roster() {
  local hi_list core_list
  # _hi_session_env's own pairs, then _hi_client_verdicts', in the order the
  # two print them: every name a printf format holds before its tab
  hi_list="$(awk '/^function _hi_(session_env|client_verdicts)\(\)/{p=1} p{print} /^}/{p=0}' "$_HI_ROOT/hi.sh" |
    grep -oE '_HI_[A-Z0-9_]+\\t' | sed -E 's/\\t$//')"
  core_list="$(printf '%s\n' "${_HI_SESSION_VARS[@]}")"
  [ "$hi_list" = "$core_list" ] || _hi_because "hi.sh: [${hi_list//$'\n'/ }], core.sh: [${_HI_SESSION_VARS[*]}]"
}

# The two workstation names are exactly the ones the roster must never grow.
function test_roster_never_names_the_workstation() {
  case " ${_HI_CHILD_ENV[*]} " in
  *" _HI_LOCAL_USER "* | *" _HI_LOCAL_HOSTNAME "*)
    _hi_because "_HI_CHILD_ENV carries a workstation name" || return 1
    ;;
  esac
}

# Every _HI_* name targets.sh reads off its environment is in the roster, or
# is one it re-derives to the same answer paths.sh gives (_HI_SSH_CONFIG:
# $HOME/.ssh/config both ways). A knob added to targets.sh and not here would
# work from a script and silently take its default from a completion.
function test_targets_env_reads_are_in_the_roster() {
  local n stray=""
  while IFS= read -r n; do
    case " ${_HI_CHILD_ENV[*]} _HI_SSH_CONFIG " in
    *" $n "*) ;;
    *) stray="$stray $n" ;;
    esac
  done < <(grep -oE '\$\{_HI_[A-Z0-9_]+:-' "$_HI_ROOT/common/targets.sh" | grep -oE '_HI_[A-Z0-9_]+' | sort -u)
  [ -z "$stray" ] || _hi_because "targets.sh reads from the environment:$stray"
}

# load.sh's session rc carries every set session value, in each dialect, and
# the quoting round-trips through the shell that will read it. The tag has
# a quote and a space and the hostname a backslash on purpose.
_HI_RC_TAG="it's a tag"
_HI_RC_HOST='box\1'

function _hi_session_rc_dir() {
  _HI_TARGET_COLOR=red _HI_TARGET_TAG="$_HI_RC_TAG" \
    _HI_LOCAL_USER=ivy _HI_LOCAL_HOSTNAME="$_HI_RC_HOST" _HI_RELEASE=1.2.3 _HI_ASCII=0 \
    _HI_LOAD_NO_INIT=1 bash -c '
    source "$_HI_HOME/say-hi/load.sh"
    _HI_SESSION_RC_DIR=""
    _hi_session_rc_setup || exit 1
    printf "%s\n" "$_HI_SESSION_RC_DIR"
  '
}

function _hi_rc_round_trips() { # <shell> <file> <assignment grep>
  local dir out
  dir="$(_hi_session_rc_dir)" || return 1
  grep "$3" "$dir/$2" >"$_HI_WORKDIR/vars.$1"
  out="$("$1" -c "source $_HI_WORKDIR/vars.$1; printf '%s|%s|%s|%s' \"\$_HI_TARGET_COLOR\" \"\$_HI_TARGET_TAG\" \"\$_HI_LOCAL_HOSTNAME\" \"\$_HI_ASCII\"" 2>&1)"
  rm -rf "$dir"
  [ "$out" = "red|$_HI_RC_TAG|$_HI_RC_HOST|0" ] || _hi_because "$1 read back: $out"
}

# An `export` in the overlay's aliases.sh or an extension reaches a child, as
# SETTINGS.md's table says, unless it is a _HI_* name
function _hi_overlay_export_rides() { # <shell> <rc> <member>
  local dir="$_HI_WORKDIR/overlay-export" out
  mkdir -p "$dir/extensions"
  printf 'export HI_RIDES_OUT=yes\nexport _HI_STAYS_IN=yes\n' >"$dir/$3"
  out="$(HOME="$_HI_WORKDIR/home" _HI_CONFIG_DIR="$dir" "$1" -c "source $2; env" 2>/dev/null | grep -E '^(HI_RIDES_OUT|_HI_STAYS_IN)=' || true)"
  rm -f "${dir:?}/$3"
  [ "$out" = "HI_RIDES_OUT=yes" ] || _hi_because "$1 child of $3 saw: [$out]"
}

# aliases.sh's $EDITOR, as a session's rc leaves it: the same editor keeps
# load.sh's flags, another editor stands, and at home nothing is held back
function _hi_overlay_editor_is() { # <want> <shell> <rc> <its export> <session>
  local dir="$_HI_WORKDIR/overlay-editor" out
  mkdir -p "$dir"
  # shellcheck disable=SC2016 # the overlay's to expand
  printf 'export EDITOR=%s\nexport VISUAL="$EDITOR"\n' "$4" >"$dir/aliases.sh"
  out="$(HOME="$_HI_WORKDIR/home" _HI_CONFIG_DIR="$dir" _HI_REMOTE_SESSION="$5" EDITOR='A=/x/y nvim -u /wired' VISUAL='A=/x/y nvim -u /wired' \
    "$2" -c "source $3; printenv EDITOR; printenv VISUAL" 2>/dev/null | paste -sd'|' -)"
  [ "$out" = "$1|$1" ] || _hi_because "$2, $4 in session [$5]: [$out], want [$1|$1]"
}

function _hi_overlay_editor_cases() { # <shell> <rc>
  local kept='A=/x/y nvim -u /wired'
  _hi_overlay_editor_is "$kept" "$1" "$2" /usr/bin/nvim 1 &&
    _hi_overlay_editor_is /usr/bin/nano "$1" "$2" /usr/bin/nano 1 &&
    _hi_overlay_editor_is /usr/bin/nvim "$1" "$2" /usr/bin/nvim ""
}

function run_exports_tests() {
  _hi_workdir exportstest
  mkdir -p "$_HI_WORKDIR/home"

  _hi_h1 "Testing what a child of a hi shell inherits (HI.47)"

  _hi_suite_begin

  _hi_h2 "Testing: the child environment is the roster"
  _hi_check "bash: a child sees only \$_HI_CHILD_ENV" _hi_env_within_roster bash "$_HI_BASHRC"
  _hi_check_requires zsh "zsh: a child sees only \$_HI_CHILD_ENV" _hi_env_within_roster zsh "$_HI_ZSHRC"
  _hi_check_requires fish "fish: a child sees only \$_HI_CHILD_ENV" _hi_env_within_roster fish "$_HI_FISH_CONFIG"
  _hi_check "bash: the roster itself is still exported" test_bash_child_still_sees_the_roster
  _hi_check_eq "bash: the values stay as shell variables" "$_HI_ROOT|$_HI_HUMAN_CENTRIC_DATE" _hi_shell_keeps_values bash "$_HI_BASHRC"
  _hi_check_requires_eq zsh "zsh: the values stay as shell variables" "$_HI_ROOT|$_HI_HUMAN_CENTRIC_DATE" _hi_shell_keeps_values zsh "$_HI_ZSHRC"
  _hi_check_requires_eq fish "fish: the values stay as shell variables" "$_HI_ROOT|$_HI_HUMAN_CENTRIC_DATE" _hi_shell_keeps_values fish "$_HI_FISH_CONFIG"
  _hi_check_requires fish "fish: __hi_bash passes session values without exporting them" test_fish_bridge_passes_session_values_without_exporting_them

  _hi_h2 "Testing: what the overlay's shell files export"
  _hi_check "bash: an aliases.sh export reaches a child" _hi_overlay_export_rides bash "$_HI_BASHRC" aliases.sh
  _hi_check_requires zsh "zsh: an aliases.sh export reaches a child" _hi_overlay_export_rides zsh "$_HI_ZSHRC" aliases.sh
  _hi_check_requires fish "fish: an aliases.sh export reaches a child" _hi_overlay_export_rides fish "$_HI_FISH_CONFIG" aliases.sh
  _hi_check "bash: an extension's export reaches a child" _hi_overlay_export_rides bash "$_HI_BASHRC" extensions/rides
  _hi_check_requires zsh "zsh: an extension's export reaches a child" _hi_overlay_export_rides zsh "$_HI_ZSHRC" extensions/rides
  _hi_check_requires fish "fish: an extension's export reaches a child" _hi_overlay_export_rides fish "$_HI_FISH_CONFIG" extensions/rides
  _hi_check "bash: aliases.sh naming the session's editor keeps its flags" _hi_overlay_editor_cases bash "$_HI_BASHRC"
  _hi_check_requires zsh "zsh: aliases.sh naming the session's editor keeps its flags" _hi_overlay_editor_cases zsh "$_HI_ZSHRC"
  _hi_check_requires fish "fish: aliases.sh naming the session's editor keeps its flags" _hi_overlay_editor_cases fish "$_HI_FISH_CONFIG"

  _hi_h2 "Testing: the rosters cannot drift"
  _hi_check "config.fish's _HI_CHILD_ENV mirror matches core.sh" _hi_fish_mirror_is _HI_CHILD_ENV
  _hi_check "config.fish's _HI_SESSION_VARS mirror matches core.sh" _hi_fish_mirror_is _HI_SESSION_VARS
  _hi_check "hi.sh's _hi_session_env names match _HI_SESSION_VARS" test_session_env_names_match_the_roster
  _hi_check "the roster never names the workstation" test_roster_never_names_the_workstation
  _hi_check "every env read in targets.sh is in the roster" test_targets_env_reads_are_in_the_roster

  _hi_h2 "Testing: load.sh re-homes the session values into the session rc"
  _hi_check "bash rc round-trips the values" _hi_rc_round_trips bash bashrc '^_HI_'
  _hi_check_requires zsh "zsh rc round-trips the values" _hi_rc_round_trips zsh .zshrc '^_HI_'
  _hi_check_requires fish "fish rc round-trips the values" _hi_rc_round_trips fish fish.config '^set -g _HI_'

  _hi_suite_end "exports"
}

run_exports_tests
