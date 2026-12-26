#!/usr/bin/env bash
# Sources common/aliases.sh in a real instance of each target shell and checks
# that every alias/var it unconditionally defines actually landed - not just
# that the file was found. Skips any shell that isn't installed.
#
# GLOSSARY: HI.30 + HI.34
# shellcheck disable=SC2329
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

# derived straight from aliases.sh so this test can't drift out of sync with
# it. Most of the file is `[ toggle-test ] && alias/export name=... || true`
# (run_alias_test turns the opt-ins on), so the patterns below allow up to
# two leading `[ ... ] &&` guards ahead of the `alias`/`export` token, still
# anchored to the start of the line so a mention of `alias x=` in a comment
# can't match. What that excludes on purpose: a two-line statement (the
# `bash`/`fish` session wrappers, whose guard and `alias` sit on separate
# physical lines), anything gated on more than two brackets, and a guard that
# holds a `$(...)`, a `command -v` probe, or bat's `[ -n "$_HI_BAT_BIN" ]` -
# those are presence gates, not toggles, so the alias behind them is
# conditional by design and _hi_test_presence checks each against the host.
# shellcheck disable=SC2016 # the literal text of that gate
_HI_SAMPLE_ALIASES=$(grep -v '"\$_HI_BAT_BIN" \]' "$_HI_ALIASES" | grep -oE '^(\[[^](]*\] && ){0,2}alias +[A-Za-z_][A-Za-z0-9_]*=' | sed -E 's/^.*alias +//; s/=$//' | sort -u | tr '\n' ' ')
_HI_SAMPLE_VARS=$(grep -oE '^(\[[^](]*\] && ){0,2}export +[A-Za-z_][A-Za-z0-9_]*=' "$_HI_ALIASES" | sed -E 's/^.*export +//; s/=$//' | tr '\n' ' ')

# posix `alias name` / `test -n "${v+x}"` work unmodified in dash, bash, and zsh;
# fish has neither - aliases are functions there, and `set -q` is its "is set"
# shellcheck disable=SC2016 # these are the scripts we write out, not code to run here
function _hi_test_script() {
  if [ "$1" = fish ]; then
    printf '%s\n' 'source "$_HI_ALIASES"; or exit 1' 'set fail 0' \
      "for a in $_HI_SAMPLE_ALIASES" '  functions -q -- $a; or begin; echo "missing alias: $a" >&2; set fail 1; end' 'end' \
      "for v in $_HI_SAMPLE_VARS" '  set -q $v; or begin; echo "missing var: $v" >&2; set fail 1; end' 'end' \
      'exit $fail'
  else
    printf '%s\n' '. "$_HI_ALIASES" || exit 1' 'fail=0' \
      "for a in $_HI_SAMPLE_ALIASES; do" '  alias "$a" >/dev/null 2>&1 || { echo "missing alias: $a" >&2; fail=1; }' 'done' \
      "for v in $_HI_SAMPLE_VARS; do" '  eval "test -n \"\${$v+x}\"" || { echo "missing var: $v" >&2; fail=1; }' 'done' \
      'exit $fail'
  fi
}

# _hi_test_shell <shell> <dir> [strict] - run the sampled-alias script in a
# real <shell>. With `strict`, hi's session mark is scrubbed from the
# environment and the shell runs under `set -u`: aliases.sh reads
# _HI_REMOTE_SESSION bare (fish can't parse ${X:-0}), so it must default it
# itself - that is the shape `hi <target> <command>` runs in. fish has no `set -u` (unset is always empty there), so its
# strict run only proves the defaulting line parses.
function _hi_test_shell() {
  local shell="$1" strict="${3:-}" output code=0
  local script="$2/$1${strict:+.strict}.test"
  local -a runner=("$shell")
  if [ -n "$strict" ]; then
    [ "$shell" = fish ] || runner+=(-u)
    runner=(env -u _HI_REMOTE_SESSION "${runner[@]}")
  fi
  _hi_test_script "$shell" >"$script"
  output=$("${runner[@]}" "$script" 2>&1) || code=$?
  [ "$code" -eq 0 ] || _hi_because "$script exited $code: $output"
}

# The presence-gated aliases the sampler above leaves out, read off the same
# file: "<alias> <bin>..." per line, from every line that both probes with
# `command -v x` (or bat's $_HI_BAT_BIN, which is bat or batcat) and defines
# an `alias name=`. A name the sampler already holds is always there, so it
# is skipped here: the two lists partition the alias names between them.
#
# Per line rather than per guard, and merged across lines by alias name: one
# line can define more than one alias and one alias name can be defined by
# more than one line. What the check asks is whether the *name* is there, so
# its bins are the union of every probe that can define it, not one row per
# line.
_HI_PRESENCE_ALIASES=$(awk -v sampled=" $_HI_SAMPLE_ALIASES" '
  /alias [A-Za-z_][A-Za-z0-9_]*=/ && (/command -v / || /"\$_HI_BAT_BIN" \]/) {
    s = $0; nb = 0
    if (index($0, "\"$_HI_BAT_BIN\" ]")) { bins[++nb] = "bat"; bins[++nb] = "batcat" }
    while (match(s, /command -v [A-Za-z0-9_-]+/)) {
      bins[++nb] = substr(s, RSTART + 11, RLENGTH - 11)
      s = substr(s, RSTART + RLENGTH)
    }
    t = $0
    while (match(t, / alias [A-Za-z_][A-Za-z0-9_]*=/)) {
      a = substr(t, RSTART + 7, RLENGTH - 8)
      t = substr(t, RSTART + RLENGTH)
      if (index(sampled, " " a " ")) continue
      if (!(a in seen)) { seen[a] = ""; name[++k] = a }
      for (i = 1; i <= nb; i++)
        if (index(" " seen[a] " ", " " bins[i] " ") == 0)
          seen[a] = seen[a] (seen[a] == "" ? "" : " ") bins[i]
    }
  }
  END { for (i = 1; i <= k; i++) print name[i], seen[name[i]] }
' "$_HI_ALIASES")

# _hi_test_presence <shell> <dir> <alias> <bin...> - an alias gated on one of
# <bin...> being on PATH (a box with none is left with its own `vim: command
# not found`). Assert it landed exactly when the host has one.
# shellcheck disable=SC2016 # the scripts we write out, not code to run here
function _hi_test_presence() {
  local shell="$1" name="$3" script="$2/$1.$3.test" want=absent output rc=0 bin
  shift 3
  for bin in "$@"; do
    command -v "$bin" >/dev/null 2>&1 && want=present
  done
  if [ "$shell" = fish ]; then
    printf '%s\n' 'source "$_HI_ALIASES"; or exit 2' "functions -q -- $name" >"$script"
  else
    printf '%s\n' '. "$_HI_ALIASES" || exit 2' "alias $name >/dev/null 2>&1" >"$script"
  fi
  output=$("$shell" "$script" 2>&1) || rc=$?
  case "$want:$rc" in
  present:0 | absent:1) return 0 ;;
  esac
  printf '  [%s] -- %s alias: wanted %s, got exit %s\n' "$shell" "$name" "$want" "$rc"
  [ -n "$output" ] && printf '%s\n' "$output" | sed 's/^/      /'
  return 1
}

# _hi_test_no_dangling <dir> [empty] - no alias names a command this PATH
# lacks: each body's first word (past a leading `command`) is another alias
# or on PATH. `empty` sources under a PATH of the check's own sed and tr and
# nothing else, where every gate has to close. bash only: the gates are the same text in every shell,
# and `alias -p` is the listing worth parsing.
# shellcheck disable=SC2016 # the script we write out, not code to run here
function _hi_test_no_dangling() {
  local script="$1/dangling${2:+.$2}.test" path="$PATH" output rc=0
  [ -z "${2:-}" ] || path="$(_hi_real_path dangling-tools sed tr)"
  cat >"$script" <<'SCRIPT'
. "$_HI_ALIASES" || exit 2
fail=0 names=" $(alias -p | sed -n 's/^alias \([^=]*\)=.*/\1/p' | tr '\n' ' ')"
while read -r n w; do
  [ -n "$n" ] || continue
  case "$names" in *" $w "*) continue ;; esac
  [ -n "$(type -P "$w")" ] || { echo "$n names $w, which is not on PATH"; fail=1; }
done <<LIST
$(alias -p | sed -n "s/^alias \([^=]*\)='\(command \)\{0,1\}\([^ ']*\).*/\1 \3/p")
LIST
exit $fail
SCRIPT
  output=$(env -u _HI_CAT_BIN -u _HI_BAT_BIN -u _HI_LS_BIN -u _HI_LS_OPTS \
    PATH="$path" "$(command -v bash)" "$script" 2>&1) || rc=$?
  [ "$rc" -eq 0 ] && return 0
  printf '%s\n' "$output" | sed 's/^/      /'
  return 1
}

# _hi_editor_in_tree <shell> <dir> <rc> <run> <rc line...> - on a target, <run>
# on a file through the alias the overlay's wiring.sh line for <rc> makes
# (GLOSSARY: HI.62), with $HOME at <dir>/<editor>state.<shell>/home and the
# session tree ($_HI_HOME there) beside it. The overlay, <rc> written as
# <rc line...> and the wiring as a client writes it, is built once per <rc>.
# shellcheck disable=SC2016 # the scripts we write out, not code to run here
function _hi_editor_in_tree() {
  local shell="$1" rc="$3" run="$4" base="$2/${3%%/*}state.$1" cfg="$2/${3%%/*}cfg" output code=0
  shift 4
  if [ ! -s "$cfg/wiring.sh" ]; then
    mkdir -p "$cfg/vim" "$cfg/nvim"
    printf '%s\n' "$@" >"$cfg/$rc"
    _hi_wiring_for "$rc" >"$cfg/wiring.sh" || _hi_because "[$shell] no wiring.sh for $rc" || return 1
  fi
  mkdir -p "$base/home" "$base/tree"
  printf 'a\n' >"$base/f.txt"
  if [ "$shell" = fish ]; then
    printf '%s\n' 'source "$_HI_CONFIG_DIR/wiring.sh"; or exit 2' "$run \$F" >"$base/t"
  else
    printf '%s\n' 'shopt -s expand_aliases 2>/dev/null' '. "$_HI_CONFIG_DIR/wiring.sh" || exit 2' "$run \"\$F\"" >"$base/t"
  fi
  output=$(env -u XDG_STATE_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME HOME="$base/home" \
    XDG_CONFIG_HOME="$base/home/.config" F="$base/f.txt" _HI_REMOTE_SESSION=1 \
    _HI_HOME="$base/tree" _HI_CONFIG_DIR="$cfg" "$shell" "$base/t" 2>&1) || code=$?
  [ "$code" -eq 0 ] || _hi_because "[$shell] ${run%% *} exited $code: $output"
}

# _hi_test_nvim_stays_in_tree <shell> <dir> - neovim writes its shada, undo,
# and vim.loader cache under the session tree, not the target's ~/.local or
# ~/.cache, even with an init.lua that turns undofile on. fish's own
# ~/.local/share/fish is not neovim's, hence the name filter.
function _hi_test_nvim_stays_in_tree() {
  local shell="$1" base="$2/nvimstate.$1"
  _hi_editor_in_tree "$shell" "$2" nvim/init.lua 'nvim --headless -c "normal! ix" -c wq' \
    'vim.loader.enable()' 'vim.opt.undofile = true' || return 1
  [ -z "$(find "$base/home" -name nvim)" ] ||
    _hi_because "[$shell] wrote outside the tree: $(find "$base/home" -name nvim | tr '\n' ' ')" || return 1
  [ -n "$(find "$base/tree/nvim/state" -path '*undo/*' -type f 2>/dev/null)" ] &&
    [ -d "$base/tree/nvim/cache/nvim/luac" ] ||
    _hi_because "[$shell] no undo file or luac cache under the tree"
}

# _hi_test_vim_stays_in_tree <shell> <dir> - ...and vim the same way: no
# viminfo, and the undo files of a vimrc that keeps them under
# $XDG_STATE_HOME are the session tree's
# shellcheck disable=SC2016 # the vimrc we write out, not code to run here
function _hi_test_vim_stays_in_tree() {
  local shell="$1" base="$2/vimstate.$1"
  _hi_editor_in_tree "$shell" "$2" vim/vimrc 'vim -es -c "normal! ix" -c wq' 'set nocompatible undofile' \
    'let &undodir = $XDG_STATE_HOME . "/vim/undo"' 'call mkdir(&undodir, "p")' </dev/null || return 1
  [ -z "$(find "$base/home" -name '.viminfo*' -o -name '*vim')" ] ||
    _hi_because "[$shell] wrote outside the tree: $(find "$base/home" -name '.viminfo*' -o -name '*vim' | tr '\n' ' ')" || return 1
  [ -n "$(find "$base/tree/vim/state/vim/undo" -type f 2>/dev/null)" ] ||
    _hi_because "[$shell] no undo file under the tree"
}

# _hi_test_nano_alias <shell> <dir> <fake> - nano's wiring.sh line (GLOSSARY:
# HI.62) aliases it to common/nano.sh, told that two of the words are hi's,
# the flag and the nanorc: the nano is chosen there, at each run, and no
# shell tests for one at its start (load/load_test.sh has what it chooses).
# shellcheck disable=SC2016 # the scripts we write out, not code to run here
function _hi_test_nano_alias() {
  local shell="$1" cfg="$2/nanocfg" t="$2/nanoalias.$1" got
  if [ ! -s "$cfg/wiring.sh" ]; then
    mkdir -p "$cfg"
    _hi_wiring_for nano/nanorc >"$cfg/wiring.sh" || _hi_because "[$shell] no wiring.sh for nano/nanorc" || return 1
  fi
  if [ "$shell" = fish ]; then
    printf '%s\n' 'source "$_HI_CONFIG_DIR/wiring.sh"; or exit 2' 'functions nano' >"$t"
  else
    printf '%s\n' '. "$_HI_CONFIG_DIR/wiring.sh" || exit 2' 'alias nano' >"$t"
  fi
  got="$(PATH="$3:$PATH" _HI_CONFIG_DIR="$cfg" "$shell" "$t" 2>&1)"
  [[ "$got" == *"sh $_HI_ROOT/common/nano.sh 2 --rcfile $cfg/nano/nanorc"* ]] ||
    _hi_because "[$shell] nano is: $got"
}

# _hi_test_ls_color <shell> <dir> - $_HI_LS_OPTS, left for hi to choose, holds
# the color flag this machine's own ls takes: `--color=auto` where it takes
# that, `-G` on a Darwin too old for it, and neither where it takes neither
# (OpenBSD's). FreeBSD's has taken `--color=auto` since 12.0, so there it is
# asserted, not only followed.
# shellcheck disable=SC2016 # the scripts we write out, not code to run here
function _hi_test_ls_color() {
  local shell="$1" t="$2/lscolor.$1" want='-F -l' os got
  os="$(uname -s 2>/dev/null)" || os=""
  if command ls --color=auto -d / >/dev/null 2>&1; then
    want='-F -l --color=auto'
  elif [ "$os" = Darwin ] && command ls -G -d / >/dev/null 2>&1; then
    want='-F -l -G'
  fi
  [ "$os" != FreeBSD ] || [ "$want" = '-F -l --color=auto' ] ||
    _hi_because "FreeBSD's ls refused --color=auto, which 12.0 and later take" || return 1
  if [ "$shell" = fish ]; then
    printf '%s\n' 'source "$_HI_ALIASES"; or exit 2' 'printf "%s\n" $_HI_LS_OPTS' >"$t"
  else
    printf '%s\n' '. "$_HI_ALIASES" || exit 2' 'printf "%s\n" "$_HI_LS_OPTS"' >"$t"
  fi
  got="$(env -u _HI_LS_OPTS "$shell" "$t" 2>&1)" || true
  [ "$got" = "$want" ] || _hi_because "[$shell] \$_HI_LS_OPTS is [$got], and this ls takes [$want]"
}

function run_alias_test() {
  _hi_h1 "Testing aliases.sh across shells"
  _hi_h2 "Sampled $(wc -w <<<"$_HI_SAMPLE_ALIASES") aliases, $(wc -w <<<"$_HI_SAMPLE_VARS") variables and $(wc -l <<<"$_HI_PRESENCE_ALIASES") presence-gated aliases"

  _hi_workdir aliases
  mkdir -p "$_HI_WORKDIR/overlay"
  export _HI_CONFIG_DIR="$_HI_WORKDIR/overlay" _HI_TOOL_ALIASES=1 _HI_SUDO_ALIAS=1 _HI_REMOTE_SESSION=1

  _hi_suite_begin
  local nvim=no vim=no nano_fake
  nano_fake="$(_hi_fake_path nanofake nano)"
  command -v nvim >/dev/null 2>&1 && nvim=yes
  vim --version 2>/dev/null | grep '+persistent_undo' >/dev/null && vim=yes
  for _hi_shell in dash bash zsh fish; do
    if ! command -v "$_hi_shell" >/dev/null 2>&1; then
      # counted, not silently dropped: an uninstalled shell has to show up in
      # the runner's skip column, the way every other suite reports one
      _hi_skip "$_hi_shell" "not installed"
      _hi_skip "$_hi_shell strict" "not installed"
      continue
    fi
    _hi_check "[$_hi_shell] loaded aliases.sh" _hi_test_shell "$_hi_shell" "$_HI_WORKDIR"
    _hi_check "[$_hi_shell] loaded with the session mark unset, strict" _hi_test_shell "$_hi_shell" "$_HI_WORKDIR" strict
    while read -r _hi_alias _hi_bins; do
      [ -n "$_hi_alias" ] || continue
      # shellcheck disable=SC2086 # the bins are a word list on purpose
      _hi_case _hi_test_presence "$_hi_shell" "$_HI_WORKDIR" "$_hi_alias" $_hi_bins
    done <<<"$_HI_PRESENCE_ALIASES"
    _hi_case _hi_test_nano_alias "$_hi_shell" "$_HI_WORKDIR" "$nano_fake"
    _hi_case _hi_test_ls_color "$_hi_shell" "$_HI_WORKDIR"
    if [ "$nvim" = yes ]; then
      _hi_case _hi_test_nvim_stays_in_tree "$_hi_shell" "$_HI_WORKDIR"
    else
      _hi_skip "$_hi_shell nvim state" "no nvim"
    fi
    if [ "$vim" = yes ]; then
      _hi_case _hi_test_vim_stays_in_tree "$_hi_shell" "$_HI_WORKDIR"
    else
      _hi_skip "$_hi_shell vim state" "no vim with persistent undo"
    fi
  done
  _hi_case _hi_test_no_dangling "$_HI_WORKDIR"
  _hi_case _hi_test_no_dangling "$_HI_WORKDIR" empty

  _hi_suite_end "" \
    "All installed shells loaded aliases.sh cleanly ($_HI_TOTAL cases)" \
    "One or more shells FAILED to load aliases.sh: $_HI_FAILED/$_HI_TOTAL"
}

run_alias_test
