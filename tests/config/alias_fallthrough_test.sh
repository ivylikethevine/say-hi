#!/usr/bin/env bash
# The two pieces of common/aliases.sh that alias_test.sh doesn't cover: the
# `command -v a || command -v b || ...` fallthrough chains, and the
# _HI_DISABLE_* guards and opt-ins that gate parts of the file. The split from
# alias_test.sh is deliberate and considered-and-kept (2026-08): that suite
# probes against the real machine's PATH, this one against a from-scratch
# fake one, and the two world-setups read better apart than interleaved.
# Both run for real in zsh,
# sh, bash, and fish against a from-scratch PATH of no-op fake binaries, so the
# results are about resolution behaviour rather than what this machine happens
# to have installed.
#
# It also guards the reason it exists: in zsh, dash, and sh (not bash, not
# fish) `command -v name` returns an *alias's* definition once one exists, so
# any chain reachable from an aliased name would silently break - see
# the resolve-before-aliasing block at the top of common/aliases.sh.
#
# GLOSSARY: HI.30 + HI.34
# shellcheck disable=SC2329
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

_HI_SHELLS="zsh sh bash fish"

function _hi_expect_winner() {
  local candidates="$1" installed="$2" c i
  for c in $candidates; do
    for i in $installed; do
      [ "$c" = "$i" ] && { printf '%s' "$c" && return; }
    done
  done
  printf ''
}

function _hi_write_check_scripts() {
  _HI_POSIX_CHECK="$_HI_WORKDIR/posix_check.sh"
  _HI_FISH_CHECK="$_HI_WORKDIR/fish_check.fish"

  cat >"$_HI_POSIX_CHECK" <<'EOF'
# an alias the shell already had, as a target's rc leaves one; bash reports
# aliases to `command -v` only with expansion on, as an interactive one has
if [ -n "${_HI_PRE_ALIAS:-}" ]; then
  [ -n "${BASH_VERSION:-}" ] && shopt -s expand_aliases
  alias "$_HI_PRE_ALIAS"
fi
# a target's editor and multiplexer aliases are the overlay's wiring.sh, which
# common/paths.sh sources there ahead of this file
# shellcheck source=/dev/null # the scenario's own, written a run ago
[ "${_HI_REMOTE_SESSION:-0}" != 1 ] || . "$_HI_CONFIG_DIR/wiring.sh" || exit 1
# core.sh's resolver, as bash.sh and zsh.zsh have it loaded ahead of this file
# shellcheck source=/dev/null # cut from core.sh a run ago
[ -z "${_HI_CORE_HELPERS:-}" ] || . "$_HI_CORE_HELPERS" || exit 1
. "$_HI_ALIASES" || exit 1
fail=0

# check_alias <name> <1|0> - the alias must exist (1) or must not (0)
check_alias() {
  if [ "$2" = 1 ]; then
    alias "$1" >/dev/null 2>&1 || { echo "expected $1 alias, missing" >&2; fail=1; }
  else
    alias "$1" >/dev/null 2>&1 && { echo "expected no $1 alias, but found one" >&2; fail=1; }
  fi
}

if [ -n "${_HI_CHECK_VAR:-}" ]; then
  case "$_HI_CHECK_VAR" in
  CAT_BIN) actual=$_HI_CAT_BIN ;;
  BAT_BIN) actual=$_HI_BAT_BIN ;;
  LS_BIN) actual=$_HI_LS_BIN ;;
  esac
  [ "$actual" = "$_HI_EXPECT" ] || { echo "$_HI_CHECK_VAR: got [$actual] want [$_HI_EXPECT]" >&2; fail=1; }
fi

# the alias $_HI_BODY_OF holds $_HI_BODY_HAS and not $_HI_BODY_LACKS
if [ -n "${_HI_BODY_OF:-}" ]; then
  body="$(alias "$_HI_BODY_OF" 2>/dev/null)"
  case "$body" in
  *"${_HI_BODY_HAS:-}"*) : ;;
  *) echo "$_HI_BODY_OF alias lacks [$_HI_BODY_HAS]: $body" >&2; fail=1 ;;
  esac
  if [ -n "${_HI_BODY_LACKS:-}" ]; then
    case "$body" in
    *"$_HI_BODY_LACKS"*) echo "$_HI_BODY_OF alias holds [$_HI_BODY_LACKS]: $body" >&2; fail=1 ;;
    esac
  fi
fi

if [ -n "${_HI_CHECK_FLAGS:-}" ]; then
  for a in nano emacs micro; do check_alias "$a" "$_HI_EXPECT_NANO"; done
  check_alias sudo "$_HI_EXPECT_SUDO"
  check_alias cat "$_HI_EXPECT_CAT_ALIAS"
  if [ -n "${_HI_EXPECT_LS_ALIAS:-}" ]; then
    check_alias ls "$_HI_EXPECT_LS_ALIAS"
    check_alias eza "$_HI_EXPECT_LS_ALIAS"
  fi
fi

# every name in $_HI_CHECK_PRESENT must be an alias, none in $_HI_CHECK_ABSENT
# (split through $( ): zsh leaves a bare $var whole)
for a in $(printf '%s' "${_HI_CHECK_PRESENT:-}"); do check_alias "$a" 1; done
for a in $(printf '%s' "${_HI_CHECK_ABSENT:-}"); do check_alias "$a" 0; done

# the session-shell wrappers: present means the body leads with `command`
# and names the rc load.sh wrote, or fish's alias-function would recurse
if [ -n "${_HI_CHECK_SESSION:-}" ]; then
  check_alias bash "$_HI_EXPECT_SESSION"
  check_alias fish "$_HI_EXPECT_SESSION"
  if [ "$_HI_EXPECT_SESSION" = 1 ]; then
    case "$(alias bash 2>/dev/null)" in
    *"command bash --rcfile $_HI_SESSION_RC/bashrc"*) : ;;
    *) echo "bash wrapper body: $(alias bash 2>/dev/null)" >&2; fail=1 ;;
    esac
    case "$(alias fish 2>/dev/null)" in
    *"command fish -C "*"$_HI_SESSION_RC/fish.config"*) : ;;
    *) echo "fish wrapper body: $(alias fish 2>/dev/null)" >&2; fail=1 ;;
    esac
  fi
fi

exit $fail
EOF

  cat >"$_HI_FISH_CHECK" <<'EOF'
if test "$_HI_REMOTE_SESSION" = 1
  # shellcheck source=/dev/null # the scenario's own, written a run ago
  source "$_HI_CONFIG_DIR/wiring.sh"; or exit 1
end
source "$_HI_ALIASES"; or exit 1
set fail 0

# check_alias <name> <1|0> - the alias must exist (1) or must not (0). `set
# fail` without a scope flag writes the script-level variable above, since it
# already exists when the function runs.
function check_alias
  if test "$argv[2]" = 1
    functions -q -- $argv[1]; or begin; echo "expected $argv[1] alias, missing" >&2; set fail 1; end
  else
    functions -q -- $argv[1]; and begin; echo "expected no $argv[1] alias, but found one" >&2; set fail 1; end
  end
end

if set -q _HI_CHECK_VAR
  switch "$_HI_CHECK_VAR"
  case CAT_BIN
    set actual $_HI_CAT_BIN
  case BAT_BIN
    set actual $_HI_BAT_BIN
  case LS_BIN
    set actual $_HI_LS_BIN
  end
  if [ "$actual" != "$_HI_EXPECT" ]
    echo "$_HI_CHECK_VAR: got [$actual] want [$_HI_EXPECT]" >&2
    set fail 1
  end
end

if set -q _HI_BODY_OF
  set body (functions -- $_HI_BODY_OF | string join \n)
  if not string match -q -- "*$_HI_BODY_HAS*" "$body"
    echo "$_HI_BODY_OF alias lacks [$_HI_BODY_HAS]: $body" >&2
    set fail 1
  end
  if test -n "$_HI_BODY_LACKS"; and string match -q -- "*$_HI_BODY_LACKS*" "$body"
    echo "$_HI_BODY_OF alias holds [$_HI_BODY_LACKS]: $body" >&2
    set fail 1
  end
end

if set -q _HI_CHECK_FLAGS
  for a in nano emacs micro; check_alias $a "$_HI_EXPECT_NANO"; end
  check_alias sudo "$_HI_EXPECT_SUDO"
  check_alias cat "$_HI_EXPECT_CAT_ALIAS"
  # `ls` is left out here on purpose: fish ships an `ls` function of its own,
  # so "no hi alias" cannot be told from "no function" the way it can in the
  # POSIX shells - the eza name is hi's alone either way
  if set -q _HI_EXPECT_LS_ALIAS
    check_alias eza "$_HI_EXPECT_LS_ALIAS"
  end
end

for a in (string split -n ' ' -- "$_HI_CHECK_PRESENT")
  check_alias $a 1
end
for a in (string split -n ' ' -- "$_HI_CHECK_ABSENT")
  check_alias $a 0
end

if set -q _HI_CHECK_SESSION
  check_alias bash "$_HI_EXPECT_SESSION"
  check_alias fish "$_HI_EXPECT_SESSION"
  if test "$_HI_EXPECT_SESSION" = 1
    if not string match -q -- "*command bash --rcfile $_HI_SESSION_RC/bashrc*" (functions bash | string join \n)
      echo "bash wrapper body: "(functions bash | string join \n) >&2
      set fail 1
    end
    if not string match -q -- "*command fish -C *$_HI_SESSION_RC/fish.config*" (functions fish | string join \n)
      echo "fish wrapper body: "(functions fish | string join \n) >&2
      set fail 1
    end
  end
end

exit $fail
EOF
}

# The overlay every scenario reads: the editor and multiplexer aliases are
# lines of the wiring.sh a client packs beside the configs that ride, so it
# holds both (GLOSSARY: HI.62). Built once; the scenarios only read it.
function _hi_write_overlay() {
  local f members="vim/vimrc nvim/init.lua helix/config.toml helix/languages.toml nano/nanorc emacs/init.el tmux/tmux.conf screenrc
    zellij/config.kdl micro/settings.json"
  _HI_OVERLAY="$_HI_WORKDIR/overlay"
  for f in $members; do
    f="$_HI_OVERLAY/$f"
    mkdir -p "${f%/*}"
    : >"$f"
  done
  # shellcheck disable=SC2086 # one member a word
  _hi_wiring_for $members >"$_HI_OVERLAY/wiring.sh" || _hi_cecho " | no wiring.sh for the overlay: every target scenario fails" "$RED"
}

# aliases.sh's last act is sourcing $_HI_CONFIG_DIR/aliases.sh when it
# exists, so the overlay's aliases win. Per shell, the tool aliases opted
# into where a shipped one is needed: a new overlay alias
# arrives; a redefinition of a shipped name wins while building on the
# shipped values; `alias cat=cat`
# takes one shipped alias back; and a config-dir-less run (the container
# fallback's shape) stays silent.
# shellcheck disable=SC2016 # the overlay lines expand in the shell under test
function _hi_run_overlay_case() {
  local shell="$1" cfgdir="$_HI_WORKDIR/overlaycfg_$2" line="" posix fish want shell_bin script out
  local -a envs=()
  local bin_var="_HI_BIN_$shell"
  shell_bin="${!bin_var}"
  case "$2" in
  present)
    line='alias overlay_probe="echo probe"' want=OVERLAY-OK
    posix="alias overlay_probe >/dev/null 2>&1 && echo $want" fish="functions -q overlay_probe; and echo $want"
    ;;
  wins)
    line='alias ls="$_HI_LS_BIN $_HI_LS_OPTS --overlay-marker"' want=WINS-OK
    envs=(_HI_ROOT="$_HI_ROOT" _HI_TOOL_ALIASES=1)
    posix="alias ls 2>/dev/null | grep -- '--overlay-marker' >/dev/null && echo $want"
    fish="functions ls | string match -q -- '*$_HI_LS_BIN*--overlay-marker*'; and echo $want"
    ;;
  drops)
    line='alias cat=cat' want=DROP-OK
    envs=(_HI_ROOT="$_HI_ROOT" _HI_TOOL_ALIASES=1)
    posix="{ alias cat 2>/dev/null | grep bat >/dev/null && echo DROP-BAD || echo DROP-OK; }"
    # the header line is metadata (fish keeps the shipped definition's
    # --wraps bat after the overlay's replaces the body), so only the body
    fish="functions cat | string match -v -r '^(#|function |end\$)' | string match -q '*bat*'; and echo DROP-BAD; or echo DROP-OK"
    ;;
  *)
    # no _HI_CONFIG_DIR in the environment at all - the backstop default must
    # leave the tail line a silent no-op, with nothing on stderr
    want=NO-OVERLAY-OK posix="echo $want" fish="and echo $want"
    ;;
  esac
  if [ -n "$line" ]; then
    mkdir -p "$cfgdir"
    printf '%s\n' "$line" >"$cfgdir/aliases.sh"
    envs+=(_HI_CONFIG_DIR="$cfgdir")
  fi
  script=". $_HI_ALIASES && $posix"
  [ "$shell" != fish ] || script="source $_HI_ALIASES; $fish"
  out="$(env -i HOME="$_HI_FAKEHOME" PATH="$PATH" _HI_ALIASES="$_HI_ALIASES" ${envs[@]+"${envs[@]}"} \
    "$shell_bin" -c "$script" 2>&1)"
  [ "$out" = "$want" ] || _hi_because "$shell said: $out"
}

# In zsh and dash (not bash, not fish) `command -v name` returns an *alias's*
# definition once one exists, so an overlay `alias cat=...` sourced ahead of
# the fallthrough chains would poison $_HI_CAT_BIN (GLOSSARY: HI.13). This
# pins the overlay below them, over a fake PATH holding only a fake `cat`.
function run_overlay_poisoning_test() {
  _hi_h1 "An overlay alias cannot poison the command -v fallthrough chains"
  local shell fakepath cfgdir
  fakepath="$(_hi_fake_path fp_poison cat)"
  cfgdir="$_HI_WORKDIR/poisoncfg"
  mkdir -p "$cfgdir"
  printf 'alias cat="echo overlay-cat"\n' >"$cfgdir/aliases.sh"

  for shell in $_HI_INSTALLED_SHELLS; do
    _hi_run_scenario "$shell" "$fakepath" \
      "overlay alias cat= does not poison \$_HI_CAT_BIN" \
      _HI_CONFIG_DIR="$cfgdir" _HI_CHECK_VAR=CAT_BIN _HI_EXPECT="$fakepath/cat"
  done
}

# Nor can an alias the shell had before hi: Ubuntu's stock root .bashrc has
# `alias ls='ls --color=auto'`, which `command -v ls` handed back as
# $_HI_LS_BIN, so the first `ls` ran `alias ... -F -l`. fish never reports one.
function run_preexisting_alias_test() {
  _hi_h1 "An alias the shell already had cannot poison the chains"
  local shell fakepath
  fakepath="$(_hi_fake_path fp_prealias ls)"
  for shell in $_HI_INSTALLED_SHELLS; do
    [ "$shell" = fish ] && continue
    _hi_run_scenario "$shell" "$fakepath" \
      "a prior alias ls= does not poison \$_HI_LS_BIN" \
      _HI_PRE_ALIAS="ls=ls --color=auto" _HI_CHECK_VAR=LS_BIN _HI_EXPECT="$fakepath/ls"
  done
}

# bash and zsh resolve through core.sh's _hi_path_lookup where the runs above
# take the `$( )` fallbacks: the same ladders again with it loaded, a
# directory named like a rung skipped, and an alias the shell already had
# ignored (GLOSSARY: HI.13)
function run_path_lookup_tests() {
  _hi_h1 "The ladders through core.sh's _hi_path_lookup"
  local helpers="$_HI_WORKDIR/path_lookup.sh" var name cands installed fakepath shell
  sed -n -e '/^function _hi_path_lookup()/,/^}/p' -e '/^function _hi_bin_is()/,/^}/p' \
    "$_HI_ROOT/common/core.sh" >"$helpers"
  for shell in bash zsh; do
    case " $_HI_INSTALLED_SHELLS " in *" $shell "*) ;; *) continue ;; esac
    for var in CAT_BIN:"bat batcat ccat cat" BAT_BIN:"bat batcat" LS_BIN:"eza ls"; do
      name="${var%%:*}" cands="${var#*:}"
      for installed in "$cands" "${cands##* }" ""; do
        _hi_ladder_case fpl "$shell" "$name" "$cands" "$installed" _HI_CORE_HELPERS="$helpers"
      done
    done
    fakepath="$(_hi_fake_path fpl_dir_rung ls)"
    mkdir -p "$fakepath/eza"
    _hi_run_scenario "$shell" "$fakepath" "a directory named eza is passed over" \
      _HI_CORE_HELPERS="$helpers" _HI_CHECK_VAR=LS_BIN _HI_EXPECT="$fakepath/ls"
    fakepath="$(_hi_fake_path fpl_prealias ls)"
    _hi_run_scenario "$shell" "$fakepath" "a prior alias ls= does not poison \$_HI_LS_BIN" \
      _HI_CORE_HELPERS="$helpers" _HI_PRE_ALIAS="ls=ls --color=auto" _HI_CHECK_VAR=LS_BIN _HI_EXPECT="$fakepath/ls"
  done
}

# A value settings.sh exports reaches the alias built from it (core.sh and
# config.fish source settings.sh ahead of this file): an *_OPTS replaces
# hi's flags, an *_ADD follows them, and eza's never reach ls. bash and zsh
# run the eza cases twice, the second through core.sh's _hi_bin_is.
function run_tool_opts_test() {
  _hi_h1 "The *_OPTS and *_ADD settings reach their aliases"
  local shell bat eza ls helper hi_bat='-P --tabs 2 --style changes,grid'
  local hi_eza='--smart-group --time-style="+%b %d %Y %H:%M"'
  bat="$(_hi_fake_path fp_batopts bat)"
  eza="$(_hi_fake_path fp_ezaopts eza ls)"
  ls="$(_hi_fake_path fp_lsopts ls)"
  for shell in $_HI_INSTALLED_SHELLS; do
    _hi_run_scenario "$shell" "$bat" "_HI_BAT_OPTS lands in the bat alias" \
      _HI_BAT_OPTS='--style plain --opts-marker' _HI_BODY_OF=bat _HI_BODY_HAS='--opts-marker'
    _hi_run_scenario "$shell" "$bat" "_HI_BAT_ADD follows hi's bat flags" \
      _HI_BAT_ADD='--add-marker' _HI_BODY_OF=bat _HI_BODY_HAS="$hi_bat --add-marker"
    _hi_run_scenario "$shell" "$bat" "_HI_BAT_ADD follows batn's numbers" \
      _HI_BAT_ADD='--add-marker' _HI_BODY_OF=batn _HI_BODY_HAS="$hi_bat,numbers --add-marker"
    for helper in "" "_HI_CORE_HELPERS=$_HI_WORKDIR/path_lookup.sh"; do
      case "$helper:$shell" in :* | *:bash | *:zsh) ;; *) continue ;; esac
      _hi_run_scenario "$shell" "$eza" "_HI_EZA_ADD follows hi's eza flags; _HI_LS_OPTS stays out${helper:+ (_hi_bin_is)}" \
        ${helper:+"$helper"} _HI_EZA_ADD='--eza-marker' _HI_LS_OPTS='--ls-marker' \
        _HI_BODY_OF=ls _HI_BODY_HAS="$hi_eza --eza-marker" _HI_BODY_LACKS=--ls-marker
      _hi_run_scenario "$shell" "$ls" "eza's settings never reach ls; _HI_LS_ADD does${helper:+ (_hi_bin_is)}" \
        ${helper:+"$helper"} _HI_EZA_OPTS='--eza-marker' _HI_EZA_ADD='--eza-marker' _HI_LS_ADD='--ls-marker' \
        _HI_BODY_OF=ls _HI_BODY_HAS='-F -l --color=auto --ls-marker' _HI_BODY_LACKS=--eza-marker
    done
  done
}

# The ls alias's color flag follows what its ls takes: `--color=auto` wherever
# that is taken, `-G` on a Darwin whose ls refuses it, and neither on any
# other system, where `-G` may not mean color (GNU's drops the group). The
# stub ls refuses `--color` alone, and the stub uname says what the case
# names.
# shellcheck disable=SC2016 # the stubs' own variables
function run_ls_color_test() {
  _hi_h1 "The ls alias colors by what its ls takes"
  local shell old new
  old="$(_hi_fake_path fp_lsold ls uname)"
  new="$(_hi_fake_path fp_lsnew ls uname)"
  _hi_script "$old/ls" '#!/bin/sh' 'case " $* " in *" --color"*) exit 2 ;; esac' 'exit 0'
  _hi_script "$old/uname" '#!/bin/sh' 'echo "$HI_TEST_UNAME"'
  cp "$old/uname" "$new/uname"
  for shell in $_HI_INSTALLED_SHELLS; do
    _hi_run_scenario "$shell" "$old" "a Darwin ls without --color takes -G" \
      HI_TEST_UNAME=Darwin _HI_BODY_OF=ls _HI_BODY_HAS='-F -l -G'
    _hi_run_scenario "$shell" "$old" "an ls without --color elsewhere gets no -G" \
      HI_TEST_UNAME=OpenBSD _HI_BODY_OF=ls _HI_BODY_HAS='-F -l' _HI_BODY_LACKS=' -G'
    _hi_run_scenario "$shell" "$new" "a Darwin ls with --color gets no -G" \
      HI_TEST_UNAME=Darwin _HI_BODY_OF=ls _HI_BODY_HAS='-F -l --color=auto' _HI_BODY_LACKS=' -G'
  done
}

function run_overlay_tests() {
  _hi_h1 "The overlay aliases.sh (sourced last: its aliases win)"
  local shell
  for shell in $_HI_INSTALLED_SHELLS; do
    _hi_check "[$shell] overlay's own alias arrives" _hi_run_overlay_case "$shell" present
    _hi_check "[$shell] overlay's redefinition of a shipped alias wins, on its flags" _hi_run_overlay_case "$shell" wins
    _hi_check "[$shell] overlay's alias cat=cat takes the shipped one back" _hi_run_overlay_case "$shell" drops
    _hi_check "[$shell] silent without a config dir" _hi_run_overlay_case "$shell" absent
  done
}

# _hi_run_scenario <shell> <fakepath> <label> [NAME=VALUE...] - a case: the
# check script in <shell> with <fakepath> its whole PATH and the pairs its
# environment. The opt-ins default to on, so every alias the file can make is
# in play; a caller sets _HI_CASE_TOOLS/_HI_CASE_SUDO to another value for
# _HI_TOOL_ALIASES/_HI_SUDO_ALIAS, or to "unset" to leave the name out.
function _hi_run_scenario() {
  _hi_check "[$1] $3" _hi_scenario "$1" "$2" "${@:4}"
}

function _hi_scenario() {
  local shell="$1" fakepath="$2" script="$_HI_POSIX_CHECK" shell_bin
  shift 2
  local -a opt_in=()
  [ "${_HI_CASE_TOOLS:-1}" = unset ] || opt_in+=("_HI_TOOL_ALIASES=${_HI_CASE_TOOLS:-1}")
  [ "${_HI_CASE_SUDO:-1}" = unset ] || opt_in+=("_HI_SUDO_ALIAS=${_HI_CASE_SUDO:-1}")
  [ "$shell" != fish ] || script="$_HI_FISH_CHECK"
  # resolved against the real (unrestricted) PATH by the caller's one-time
  # probe, since $fakepath below is deliberately too narrow to contain the
  # shell binary itself; only installed shells ever reach here
  local bin_var="_HI_BIN_$shell"
  shell_bin="${!bin_var}"
  # $_HI_ROOT is what aliases.sh resolves its overlay-source tail through, and
  # the only answer three dialects share (sh and fish have no $BASH_SOURCE).
  env -i HOME="$_HI_FAKEHOME" PATH="$fakepath" _HI_ALIASES="$_HI_ALIASES" \
    _HI_ROOT="$_HI_ROOT" _HI_CONFIG_DIR="$_HI_OVERLAY" \
    ${opt_in[@]+"${opt_in[@]}"} \
    "$@" "$shell_bin" "$script" 2>"$_HI_WORKDIR/err" || _hi_because "the $shell check failed: $(cat "$_HI_WORKDIR/err")"
}

# _hi_ladder_case <fakepath prefix> <shells> <ladder> <candidates> <installed>
# [NAME=VALUE...] - <ladder> with <installed> alone on PATH, in each of
# <shells>: its variable is _hi_expect_winner's binary there, or empty
function _hi_ladder_case() {
  local prefix="$1" shells="$2" name="$3" cands="$4" installed="$5" expect fakepath shell
  shift 5
  expect="$(_hi_expect_winner "$cands" "$installed")"
  # shellcheck disable=SC2086 # $installed is an intentionally unquoted word list
  fakepath="$(_hi_fake_path "${prefix}_${name}_${installed// /}" $installed)"
  for shell in $shells; do
    _hi_run_scenario "$shell" "$fakepath" "$name installed=[${installed:-none}] -> want [${expect:-empty}]" \
      "$@" _HI_CHECK_VAR="$name" _HI_EXPECT="${expect:+$fakepath/$expect}"
  done
}

function run_fallthrough_tests() {
  _hi_h1 "Fallthrough (command -v a || b || ...) resolution"
  local var name cands mid installed

  # BAT_BIN is the one chain here with no floor: it is deliberately empty when
  # nothing in it is installed, which is what aliases.sh gates the
  # bat-syntax $_HI_BAT_OPTS on. _hi_expect_winner already returns empty for
  # that case, so the no-floor chain needs no special handling - only listing.
  for var in CAT_BIN:"bat batcat ccat cat" BAT_BIN:"bat batcat" LS_BIN:"eza ls"; do
    name="${var%%:*}" cands="${var#*:}"
    mid="${cands#* }"
    for installed in "$cands" "${cands##* }" "${mid%% *}" ""; do
      _hi_ladder_case fp "$_HI_INSTALLED_SHELLS" "$name" "$cands" "$installed"
    done
  done
}

# `sudo` is asserted *present* on the first row: the cheapest pin on the
# file's tail being reached at all in three dialects. Its own opt-in is
# _HI_SUDO_ALIAS, the second row off and the third unset. A target's, where
# the editors' aliases are the wiring's whatever the opt-in says.
function run_flag_tests() {
  _hi_h1 "_HI_SUDO_ALIAS opt-in"
  local shell fakepath
  fakepath="$(_hi_fake_path fp_flags vi cat nano emacs micro sudo)"

  for combo in "1 1" "0 0" "0 unset"; do
    # shellcheck disable=SC2086 # fixed 2-field combo, splitting is intended
    set -- $combo
    local want_sudo="$1" sa="$2"
    for shell in $_HI_INSTALLED_SHELLS; do
      _HI_CASE_SUDO="$sa" \
        _hi_run_scenario "$shell" "$fakepath" \
        "_HI_SUDO_ALIAS=$sa" \
        _HI_REMOTE_SESSION=1 _HI_CHECK_FLAGS=1 _HI_EXPECT_NANO=1 _HI_EXPECT_SUDO="$want_sudo" _HI_EXPECT_CAT_ALIAS=1
    done
  done
}

# The cat/catn rebind is unconditional once $_HI_CAT_BIN resolves to
# anything - even down to plain cat, its floor - so the opt-in is tested the
# same way as _HI_SUDO_ALIAS above: does the alias exist at all,
# regardless of what it would ultimately run. The one opt-in covers the
# styled eza wrapper and bat's own names too, and the binary lookups
# behind them: off, $_HI_CAT_BIN stays empty.
function run_tool_aliases_flag_tests() {
  local shell fakepath
  _hi_h1 "The default bat options leave the theme to bat's config"
  fakepath="$(_hi_fake_path fp_batconf bat)"
  for shell in $_HI_INSTALLED_SHELLS; do
    _hi_run_scenario "$shell" "$fakepath" \
      "default _HI_BAT_OPTS carry no --theme" \
      _HI_BODY_OF=bat _HI_BODY_HAS='-P --tabs 2 --style changes,grid' _HI_BODY_LACKS=--theme
  done
  _hi_h1 "_HI_TOOL_ALIASES opt-in"
  fakepath="$(_hi_fake_path fp_toolflags cat bat vi eza nano emacs micro sudo)"

  for combo in "1 1" "0 0" "unset 0"; do
    # shellcheck disable=SC2086 # fixed 2-field combo, splitting is intended
    set -- $combo
    local ta="$1" want="$2" cat_bin="" bats=ABSENT
    [ "$want" = 1 ] && cat_bin="$fakepath/bat" bats=PRESENT
    for shell in $_HI_INSTALLED_SHELLS; do
      _HI_CASE_TOOLS="$ta" \
        _hi_run_scenario "$shell" "$fakepath" \
        "_HI_TOOL_ALIASES=$ta" \
        _HI_REMOTE_SESSION=1 _HI_CHECK_FLAGS=1 _HI_EXPECT_NANO=1 _HI_EXPECT_SUDO=1 _HI_EXPECT_CAT_ALIAS="$want" \
        _HI_EXPECT_LS_ALIAS="$want" _HI_CHECK_VAR=CAT_BIN _HI_EXPECT="$cat_bin" \
        "_HI_CHECK_$bats=bat batcat batn catn"
    done
  done
}

# micro's alias is a target's, like every editor's: at home there is none,
# and on a target its config rode with the line that names it
function run_micro_tests() {
  _hi_h1 "micro's alias on a target only"
  local shell fakepath
  fakepath="$(_hi_fake_path fp_micro cat micro)"
  for shell in $_HI_INSTALLED_SHELLS; do
    _hi_run_scenario "$shell" "$fakepath" "at home: no micro alias" \
      _HI_REMOTE_SESSION=0 _HI_CHECK_ABSENT=micro
    _hi_run_scenario "$shell" "$fakepath" "on a target: micro reads its config" \
      _HI_REMOTE_SESSION=1 _HI_CHECK_PRESENT=micro
  done
}

# No alias for a package that is not installed: every gated name lands with
# its tool on PATH and is absent without it, on a target, where the editors'
# and the multiplexers' ride in wiring.sh; cat is the one tool on the bare PATH, the
# floor of its own ladder. At home none of them is aliased, whatever is
# installed: every tool there reads its own config.
function run_presence_tests() {
  _hi_h1 "An alias exists only where its tool does"
  local shell gated="nano emacs micro vim nvim hx tmux screen zellij sudo bat batcat batn catn eza"
  local all bare
  all="$(_hi_fake_path fp_all cat nano emacs micro vim nvim hx tmux screen zellij sudo bat eza)"
  bare="$(_hi_fake_path fp_bare cat)"
  for shell in $_HI_INSTALLED_SHELLS; do
    _hi_run_scenario "$shell" "$all" "every tool installed: every gated alias" \
      _HI_REMOTE_SESSION=1 _HI_CHECK_PRESENT="$gated cat ls"
    _hi_run_scenario "$shell" "$bare" "only cat installed: no gated alias" \
      _HI_REMOTE_SESSION=1 _HI_CHECK_ABSENT="$gated" _HI_CHECK_PRESENT=cat
    _hi_run_scenario "$shell" "$all" "at home: no editor or multiplexer alias" \
      _HI_REMOTE_SESSION=0 _HI_CHECK_ABSENT="nano emacs micro vim nvim hx tmux screen zellij"
  done
}

# The bash/fish session wrappers (GLOSSARY: HI.46) are two-line statements,
# which alias_test.sh's sampler skips on purpose, so this is their only
# assertion: defined when _HI_REMOTE_SESSION=1 and load.sh's rc for that
# shell exists, absent when either is missing - the install machine must
# never have `bash` rebound, and the container fallback has no rc dir.
function run_session_wrapper_tests() {
  _hi_h1 "The bash/fish session wrappers"
  local shell fakepath rcdir emptydir
  fakepath="$(_hi_fake_path fp_session cat)"
  rcdir="$_HI_WORKDIR/session_rc"
  emptydir="$_HI_WORKDIR/session_rc_empty"
  mkdir -p "$rcdir" "$emptydir"
  printf '# bashrc\n' >"$rcdir/bashrc"
  printf '# fish.config\n' >"$rcdir/fish.config"

  for shell in $_HI_INSTALLED_SHELLS; do
    _hi_run_scenario "$shell" "$fakepath" \
      "remote session with both rcs: bash and fish are wrapped" \
      _HI_REMOTE_SESSION=1 _HI_SESSION_RC="$rcdir" _HI_CHECK_SESSION=1 _HI_EXPECT_SESSION=1
    _hi_run_scenario "$shell" "$fakepath" \
      "remote session, rcs absent: neither is wrapped" \
      _HI_REMOTE_SESSION=1 _HI_SESSION_RC="$emptydir" _HI_CHECK_SESSION=1 _HI_EXPECT_SESSION=0
    _hi_run_scenario "$shell" "$fakepath" \
      "not a remote session: neither is wrapped" \
      _HI_REMOTE_SESSION=0 _HI_SESSION_RC="$rcdir" _HI_CHECK_SESSION=1 _HI_EXPECT_SESSION=0
  done
}

function run_alias_fallthrough_test() {
  _hi_h1 "Testing aliases.sh fallthrough + flag logic across shells"

  _hi_workdir aliasfallthrough
  _HI_FAKEHOME="$_HI_WORKDIR/home"
  mkdir -p "$_HI_FAKEHOME"

  _hi_write_check_scripts
  _hi_write_overlay

  # Resolved once here rather than re-probed inside the scenario loops, which
  # ask the same question 64 times over. The resolved *path* is what gets
  # kept, not just the name: $fakepath is deliberately too narrow to contain
  # the shell binary, so every scenario needs the real path anyway.
  local missing="" shell shell_path
  _HI_INSTALLED_SHELLS=""
  for shell in $_HI_SHELLS; do
    if shell_path="$(command -v "$shell" 2>/dev/null)"; then
      printf -v "_HI_BIN_$shell" '%s' "$shell_path"
      _HI_INSTALLED_SHELLS="$_HI_INSTALLED_SHELLS $shell"
    else
      missing="$missing $shell"
    fi
  done
  [ -n "$missing" ] && _hi_cecho " | not installed, skipped:$missing" "$YELLOW"

  _hi_suite_begin
  # the vim and bat/eza ladders moved to tests/scripts/configure_test.sh,
  # which already sources configure.sh to call _hi_tool_alias_preview - it
  # reads its alias back from a real `source common/aliases.sh`, so nothing
  # here can drift from it to pin - this suite only sources common/aliases.sh
  run_fallthrough_tests
  run_flag_tests
  run_tool_aliases_flag_tests
  run_micro_tests
  run_presence_tests
  run_overlay_tests
  run_overlay_poisoning_test
  run_preexisting_alias_test
  run_path_lookup_tests
  run_tool_opts_test
  run_ls_color_test
  run_session_wrapper_tests

  _hi_suite_end "" \
    "All fallthrough + flag scenarios passed on every installed shell ($_HI_TOTAL scenarios)" \
    "$_HI_FAILED/$_HI_TOTAL fallthrough + flag scenarios FAILED"
}

run_alias_fallthrough_test
