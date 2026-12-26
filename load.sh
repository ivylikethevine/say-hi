#!/usr/bin/env bash
# The target half (forked from sshrc): header, session rc, shell handoff, undo.

# `bash --rcfile` skips the login chain; restore it before strict mode, which
# profile scripts are not safe under. $_HI_HOME and $_HI_ROOT are restored
# after, since a target's own say-hi exports them in that chain. $_HI_ROOT is
# not put on $PATH (a /tmp path there fails hardening scans); `hi` is an
# alias, and only an overlay bin/ joins $PATH. This shell runs no shell hooks
# (GLOSSARY: HI.67).
function _hi_restore_profile() {
  local _hi_rp_home="${_HI_HOME:-}" _hi_rp_root="${_HI_ROOT:-}"
  _hi_hooks_ran=1
  if [ -r /etc/profile ]; then source /etc/profile; fi
  # shellcheck disable=SC1090 # target-specific files, no fixed location
  if [ -r ~/.bash_profile ]; then
    source ~/.bash_profile
  elif [ -r ~/.bash_login ]; then
    source ~/.bash_login
  elif [ -r ~/.profile ]; then
    source ~/.profile
  fi
  [ -n "$_hi_rp_home" ] && export _HI_HOME="$_hi_rp_home"
  [ -n "$_hi_rp_root" ] && export _HI_ROOT="$_hi_rp_root"
  # a wired ~/.bashrc in the chain sourced that tree's core.sh too, and its
  # load guard would skip ours: every path would stay pointed at that tree
  unset _hi_core_loaded _hi_hooks_ran
  return 0
}

# only hi's remote paths chainload this file, so this is how paths.sh tells
# "reached via hi" from "the machine say-hi lives on". Ahead of the profile
# chain: a Debian ~/.profile sources ~/.bashrc, and a target with its own hi
# wired there would otherwise greet with its Online header before ours.
export _HI_REMOTE_SESSION=1

# _HI_LOAD_NO_INIT=1: functions only, no profile chain - install.sh's source
# guard as an env var, since this file is only ever sourced.
[ "${_HI_LOAD_NO_INIT:-0}" = 1 ] || _hi_restore_profile

# The profile chain ran in an interactive bash, and bash expands aliases when
# it parses a function: a target's `alias mv='mv -v'` would chatter from every
# function below. Back on at the end of the file, for the `hi <target> <cmd>`
# line the bootloader runs after it (hi_info is an alias).
_hi_load_aliases=0
! shopt -q expand_aliases || _hi_load_aliases=1
shopt -u expand_aliases

set -euo pipefail

: "${_HI_HOME:=$(CDPATH='' builtin cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
# a session's tree is the one the bootstrap unpacked, always say-hi under it
: "${_HI_ROOT:=$_HI_HOME/say-hi}"
# shellcheck source=./common/core.sh
source "$_HI_ROOT/common/core.sh"
# with the header off, the client sent no header.sh
# shellcheck source=./common/header.sh
[[ "${_HI_DISABLE_HEADER:-0}" == 1 ]] || source "$_HI_HEADER"
# the kept session's target half (GLOSSARY: HI.65). A tree whose client
# switched it off came without the file, and these stand in.
if [ -r "$_HI_ROOT/common/keep.sh" ]; then
  # shellcheck source=./common/keep.sh
  source "$_HI_ROOT/common/keep.sh"
else
  function _hi_keep_claim() { :; }
  function _hi_keep_holds() { return 1; }
  function _hi_keep_panes() { :; }
  function _hi_keep_watch() { :; }
  function _hi_keep_stays() { return 1; }
fi

# The bootloader shell runs `hi <target> <cmd>` and starts the session shell,
# so both inherit only _HI_CHILD_ENV from here. Skipped under
# _HI_LOAD_NO_INIT, for install.sh and the suites. GLOSSARY: HI.47
[ "${_HI_LOAD_NO_INIT:-0}" = 1 ] || _hi_unexport

# _hi_path_extend - the directories a login keeps tools in that a command
# over ssh may never reach, put at the end of $PATH where they exist: sshd's
# $PATH and the profile chain above leave out Apple silicon's Homebrew (its
# shellenv line is a .zprofile's or a config.fish's) and, per distribution, a
# user's own. The login shell's directory, from an absolute $SHELL, leads.
# After the target's own, so none stands in for one of its commands; the
# session shell and `hi <target> <cmd>` inherit them.
function _hi_path_extend() {
  local d login="${SHELL:-}"
  for d in "${login%/*}" /opt/homebrew/bin /usr/local/bin /home/linuxbrew/.linuxbrew/bin \
    "$HOME/.local/bin" "$HOME/.cargo/bin" "$HOME/.nix-profile/bin" \
    /nix/var/nix/profiles/default/bin /run/current-system/sw/bin /snap/bin; do
    case "$d" in /?*) ;; *) continue ;; esac
    case ":$PATH:" in *":$d:"*) continue ;; esac
    [ ! -d "$d" ] || PATH="$PATH:$d"
  done
  return 0
}
[ "${_HI_LOAD_NO_INIT:-0}" = 1 ] || _hi_path_extend

# The overlay's bin/ (GLOSSARY: HI.58), last on $PATH so nothing in it stands
# in for a command of the target's. Set here, where `hi <target> <cmd>` and
# the session shell both inherit it.
# Never on an unset $_HI_CONFIG_DIR, which would name /bin (GLOSSARY: HI.60).
[ "${_HI_LOAD_NO_INIT:-0}" = 1 ] || [ -z "${_HI_CONFIG_DIR:-}" ] || [ ! -d "$_HI_CONFIG_DIR/bin" ] || PATH="$PATH:$_HI_CONFIG_DIR/bin"

# Everything hi put on the target and nothing the target had. hi never writes
# to a target's own login files, so there is nothing to strip back out.
function clean_all() {
  # A session that holds its tree (hi.hold, the name) and has lost its
  # terminal was dropped: the tree is left to the watcher's timer under
  # hi.held, the watcher, this shell, and the name a connect takes it by. An
  # `exit` still has its terminal, and takes the tree with it.
  local held=""
  if [ -n "${_hi_keep_tty:-}" ] && ! [ -t 0 ] && _hi_signal 0 "${_hi_tree_watch_pid:-}" "$$" &&
    read -r held 2>/dev/null <"$_HI_ROOT/hi.hold" && [ -n "$held" ] &&
    printf '%s %s %s\n' "$_hi_tree_watch_pid" "$$" "$held" 2>/dev/null >"$_HI_ROOT/hi.held"; then
    _hi_clean_rc_dir
    return 0
  fi
  # the tree's watcher (_hi_tree_watch), which takes its own sleep with it
  [ -z "${_hi_tree_watch_pid:-}" ] || _hi_signal TERM "$_hi_tree_watch_pid" "$$"
  # a kept session's timeout watcher, by process group: its `sleep` goes too
  [ -z "${_hi_keep_watch_pid:-}" ] || _hi_signal TERM "-$_hi_keep_watch_pid" "$$"
  _hi_clean_tree
  _hi_clean_rc_dir
  # an owner pane is its session: the panes opened beside it run on this
  # tree's rc (_hi_keep_panes), and go with it
  [ -z "${_HI_KEEP_MUX:-}" ] || _hi_keep_kill >/dev/null 2>&1
  return 0
}

# The rc directory nests under $_HI_CLEANUP when there is one, and goes with
# the tree; this removal is for a session with no disposable tree - a local
# install's own shells - and for a tree that is kept or held, whose next
# session writes its own
function _hi_clean_rc_dir() {
  [ -z "${_HI_SESSION_RC_DIR:-}" ] || [ ! -d "$_HI_SESSION_RC_DIR" ] || rm -rf "$_HI_SESSION_RC_DIR"
}

function _hi_clean_tree() {
  [ -n "${_HI_CLEANUP:-}" ] || return 0
  # hi.kept is an owner pane's claim on the tree (_hi_keep_claim). A session
  # kept from inside another shares that one's tree, and the last of the two
  # to go removes it: the first leaves a claimed tree be, and the pane gives
  # its claim up and leaves the tree while $_HI_KEEP_OUTER, the shell it was
  # kept from, still runs
  if [ -z "${_HI_KEEP_MUX:-}" ]; then
    [ ! -e "$_HI_ROOT/hi.kept" ] || return 0
  elif [ -n "${_HI_KEEP_OUTER:-}" ]; then
    rm -f "$_HI_ROOT/hi.kept"
    ! kill -0 "$_HI_KEEP_OUTER" 2>/dev/null || return 0
  fi
  # $_HI_CLEANUP is $_HI_ROOT's parent - the whole disposable tree
  rm -rf "$_HI_CLEANUP"
  return 0
}

# [outvar]: with $SHELL set the body is all builtins, so a $( ) would fork
# for a value the shell already has. GLOSSARY: HI.05
function _hi_login_shell() {
  local shell="${SHELL:-}" user
  if [ -z "$shell" ]; then
    _hi_whoami >/dev/null # primes the memo; read the variable, not a $( )
    user="$_HI_WHOAMI_CACHE"
    shell="$(getent passwd "$user" 2>/dev/null | awk -F: '{ print $NF }')"
    [ -n "$shell" ] || shell="$(awk -F: -v u="$user" '$1 == u { print $NF }' /etc/passwd 2>/dev/null)"
  fi
  _hi_out "${1:-}" "${shell##*/}"
}

# fish before 3.3 cannot run config.fish: 3.2 has no `--no-config` for its
# parse gate, and 3.1's `-n` refuses every `export NAME=value`, so a target
# with one gets the next shell down. A version that will not read counts as
# new enough.
function _hi_fish_new_enough() {
  local v
  v="$(fish --version 2>/dev/null)" || return 0
  case "${v##* }" in [0-2].* | 3.[0-2] | 3.[0-2].*) return 1 ;; esac
  return 0
}

# $_HI_SHELL_PREFERENCE's words first (`login` by default: the user's login
# shell, where hi styles it), then $_HI_SHELL_TREE, not a literal of its own;
# its bash-less tiers are reachable only where bash is absent, and this file
# is bash, so what survives is fish > zsh > bash behind the preference.
# GLOSSARY: HI.25 - why login leads. [outvar] for _hi_login_shell's reason.
function _hi_session_shell() {
  # bash as the starting value, not a second exit point: the loop only
  # narrows it. Prefixed locals (GLOSSARY: HI.04), since $1 is an outvar name.
  local _hi_ss_want _hi_ss_found=bash
  # shellcheck disable=SC2086 # the split is the point: one word per shell
  for _hi_ss_want in ${_HI_SHELL_PREFERENCE:-$_HI_SHELL_PREFERENCE_DEFAULT} $_HI_SHELL_TREE; do
    [ "$_hi_ss_want" = login ] && _hi_login_shell _hi_ss_want
    if _hi_shell_wired "$_hi_ss_want" && command -v "$_hi_ss_want" >/dev/null 2>&1 &&
      { [ "$_hi_ss_want" != fish ] || _hi_fish_new_enough; }; then
      _hi_ss_found="$_hi_ss_want"
      break
    fi
  done
  _hi_out "${1:-}" "$_hi_ss_found"
}

# Where the session shell's rc files go: a directory of hi's own, never the
# target's $HOME. Made by _hi_session_rc_setup, removed by clean_all on the
# *same* exit hook - _hi_on_exit is a `trap ... EXIT`, and a second call
# would replace the first.
_HI_SESSION_RC_DIR=""

# <value> as one single-quoted fish word: fish's single quotes know only \'
# and \\. Walked a character at a time because bash 3.2 unescapes a
# ${x//a/b} replacement differently from bash 4+, and a backslash that comes
# out doubled ends the fish string early.
function _hi_fishquote() {
  local _in="$2" _out="" _c
  # a path with nothing to escape, the usual case, skips the walk
  case "$_in" in
  *\\* | *\'*) ;;
  *)
    printf -v "$1" "'%s'" "$_in"
    return 0
    ;;
  esac
  while [ -n "$_in" ]; do
    _c="${_in%"${_in#?}"}"
    _in="${_in#?}"
    case "$_c" in
    \\ | \') _out="$_out\\$_c" ;;
    *) _out="$_out$_c" ;;
    esac
  done
  printf -v "$1" "'%s'" "$_out"
}

# _hi_session_sh_rc <target lines> <hi rc> <out> - the shape bash and zsh
# share: the lines that source the target's own rc, the client's verdicts
# ($sh_vars, the caller's local), then hi's rc
function _hi_session_sh_rc() {
  local q
  printf -v q '%q' "$2"
  {
    printf '%s\n' "$1"
    printf '%s' "$sh_vars"
    printf '. %s\n' "$q"
  } >"$3"
}

# _hi_session_rc_setup - writes every shell's rc into one mktemp directory
# and exports the variables that point shells at them (--rcfile, ZDOTDIR,
# $ENV, fish's -C). Each sources the target's own rc first, then hi's.
# Idempotent; %q on every path, since $TMPDIR is the target's.
#
# shellcheck disable=SC2016 # the single quotes are the point: $HOME and
# $ZDOTDIR are the *target's* to expand when it reads these files, not this
# script's to expand while writing them
function _hi_session_rc_setup() {
  [ -z "$_HI_SESSION_RC_DIR" ] || return 0
  if [ -n "${_HI_CLEANUP:-}" ]; then
    _HI_SESSION_RC_DIR="$(mktemp -d "$_HI_CLEANUP/hi.rc.XXXXXX")" || return 1
  else
    _HI_SESSION_RC_DIR="$(mktemp -d -t hi.rc.XXXXXX)" || return 1
  fi
  local dir="$_HI_SESSION_RC_DIR" q zsh_rc

  # The client's verdicts ($_HI_SESSION_VARS, exported into this process by
  # hi.sh) as plain assignments in each rc: the session shell unexports every
  # _HI_* name outside _HI_CHILD_ENV, so a nested shell gets them from here.
  # Only the set ones: an empty tag and an absent one read the same.
  # GLOSSARY: HI.47
  local v sh_vars="" fish_vars=""
  # ...and this session's tree, re-pointed after the target's rc: one wired
  # for a say-hi of its own exports _HI_HOME at that tree and loads its
  # core.sh, whose load guard would skip ours
  for v in _HI_HOME _HI_ROOT _HI_CONFIG_DIR; do
    printf -v q '%q' "${!v}"
    sh_vars="${sh_vars}export $v=$q"$'\n'
    _hi_fishquote q "${!v}"
    fish_vars="${fish_vars}set -gx $v $q"$'\n'
  done
  sh_vars="${sh_vars}unset _hi_core_loaded"$'\n'
  # A session that may hold its tree (_hi_keep_holds) notes the directory it
  # is in while hi.hold says it does, for the connect that takes the tree
  # after a drop: at each prompt in bash and zsh, the last command's status
  # kept for the hooks behind it, and at each change in fish. Builtins, no
  # fork.
  if [ -n "${_hi_keep_tty:-}" ]; then
    local hold
    printf -v q '%q' "$_HI_ROOT/hi.cwd"
    printf -v hold '%q' "$_HI_ROOT/hi.hold"
    sh_vars="${sh_vars}_hi_held_cwd() { local e=\$?; [ ! -e $hold ] || printf '%s\\n' \"\$PWD\" 2>/dev/null >$q; return \$e; }"$'\n'
    sh_vars="${sh_vars}[ -n \"\${ZSH_VERSION:-}\" ] && precmd_functions+=(_hi_held_cwd) || PROMPT_COMMAND=\"_hi_held_cwd\${PROMPT_COMMAND:+; \$PROMPT_COMMAND}\""$'\n'
    _hi_fishquote q "$_HI_ROOT/hi.cwd"
    _hi_fishquote hold "$_HI_ROOT/hi.hold"
    fish_vars="${fish_vars}function _hi_held_cwd --on-variable PWD; test -e $hold; and echo \$PWD >$q 2>/dev/null; end"$'\n'
  fi
  for v in "${_HI_SESSION_VARS[@]}"; do
    [ -n "${!v-}" ] || continue
    printf -v q '%q' "${!v}"
    sh_vars="$sh_vars$v=$q"$'\n'
    _hi_fishquote q "${!v}"
    fish_vars="${fish_vars}set -g $v $q"$'\n'
  done
  # the colors the header resolved, which bash and zsh would read the colors
  # file again for (_hi_prime_identity); fish keeps a memo of its own
  for v in _HI_USER_COLOR _HI_HOST_COLOR; do
    [ -n "${!v-}" ] || continue
    printf -v q '%q' "${!v}"
    sh_vars="$sh_vars$v=$q"$'\n'
  done

  _hi_session_sh_rc '[ -r "$HOME/.bashrc" ] && . "$HOME/.bashrc"' "$_HI_BASHRC" "$dir/bashrc"

  # ZDOTDIR moves *all* of zsh's startup files, so each of the target's needs
  # a shim. A .zshenv that sets ZDOTDIR itself would have zsh read that
  # directory's .zshrc and never hi's, so its shim runs it with ZDOTDIR unset,
  # keeps what it chose, and points zsh back here; the others source the
  # target's file under that ZDOTDIR. The session's zsh is a login shell
  # (_hi_session_shell_cmd), so .zprofile and .zlogin have theirs: an ssh
  # login reads both, and Homebrew's shellenv line is a .zprofile's. An
  # /etc/zprofile may have rebuilt $PATH by then (Alpine's sources
  # /etc/profile), so the overlay's bin/ goes back on it.
  local f bin=""
  printf -v q '%q' "$dir"
  {
    printf 'unset ZDOTDIR\n'
    printf '[ -r "$HOME/.zshenv" ] && . "$HOME/.zshenv"\n'
    printf '_hi_zdotdir="${ZDOTDIR:-$HOME}"\n'
    printf 'export ZDOTDIR=%s\n' "$q"
  } >"$dir/.zshenv"
  [ -z "${_HI_CONFIG_DIR:-}" ] || [ ! -d "$_HI_CONFIG_DIR/bin" ] || printf -v bin '%q' "$_HI_CONFIG_DIR/bin"
  for f in .zprofile .zshrc .zlogin; do
    printf -v zsh_rc 'ZDOTDIR="${_hi_zdotdir:-$HOME}"\n[ -r "$ZDOTDIR/%s" ] && . "$ZDOTDIR/%s"\nexport ZDOTDIR=%s' "$f" "$f" "$q"
    case "$f" in
    .zprofile)
      {
        printf '%s\n' "$zsh_rc"
        [ -z "$bin" ] || printf '[[ ":$PATH:" == *:%s:* ]] || PATH="$PATH":%s\n' "$bin" "$bin"
      } >"$dir/$f"
      ;;
    .zshrc) _hi_session_sh_rc "$zsh_rc"$'\n''[[ -o login ]] || unset _hi_zdotdir' "$_HI_ZSHRC" "$dir/$f" ;;
    *) printf '%s\n' "$zsh_rc" 'unset _hi_zdotdir' >"$dir/$f" ;;
    esac
  done

  # fish reads config.fish before -C, so the host's config is already in place
  # by the time this is sourced - the same order as above, for free. The
  # header is our greeting, hence fish_greeting.
  _hi_fishquote q "$_HI_FISH_CONFIG"
  {
    printf "set fish_greeting ''\n"
    printf '%s' "$fish_vars"
    printf 'source %s\n' "$q"
  } >"$dir/fish.config"

  # $ENV is what sh, dash, and ash read for an *interactive* shell. Settings,
  # aliases and paths only, the same subset the bash-less fallback gets - the
  # settings first, since _hi_unexport kept their toggles out of the
  # environment and aliases.sh reads them
  printf -v q '%q' "$_HI_ROOT"
  {
    printf '[ -r %s/config/settings.sh ] && . %s/config/settings.sh\n' "$q" "$q"
    printf '[ -r %s/common/paths.sh ] && . %s/common/paths.sh\n' "$q" "$q"
    printf '[ -r %s/common/aliases.sh ] && . %s/common/aliases.sh\n' "$q" "$q"
  } >"$dir/shrc"

  # Exported, so a shell started *inside* the session inherits them. ZDOTDIR
  # and ENV do the whole job for zsh and sh/dash/ash, even when the starter is
  # not a shell. bash and fish have no such variable, so aliases.sh defines a
  # wrapper for each off $_HI_SESSION_RC. GLOSSARY: HI.46
  export _HI_SESSION_RC="$dir"
  export ZDOTDIR="$dir"
  export ENV="$dir/shrc"
  return 0
}

# _hi_session_shell_cmd <shell> - how to start the session's shell so that it
# reads hi's rc without that rc having been written into the target's $HOME,
# into the caller's shell_cmd
function _hi_session_shell_cmd() {
  case "$1" in
  bash) shell_cmd=(bash --rcfile "$_HI_SESSION_RC_DIR/bashrc" -i) ;;
  fish) shell_cmd=(fish -C "source $_HI_SESSION_RC_DIR/fish.config" -i) ;;
  # _hi_session_rc_setup already exported ZDOTDIR; a login shell, so the
  # target's .zprofile and .zlogin run as an ssh login runs them, where
  # bash's login files are restored by hand (_hi_restore_profile)
  zsh) shell_cmd=(zsh -l -i) ;;
  *) shell_cmd=("$1" -i) ;;
  esac
}

# _hi_session_editor [name...] - the session's $EDITOR, with hi's flags: the
# first installed of $_HI_EDITOR, the names given (the client's $EDITOR and
# $VISUAL), and the ladder, less editors switched off (all off: the target's
# own). Flags come from the editor's alias (wiring.sh or aliases.sh, sourced
# in the caller's subshell); one with no alias goes bare.
function _hi_session_editor() {
  local e body
  # no parse of the overlay's aliases.sh first: the session's shell does
  # that, and here it would be a fork a call
  _HI_ALIAS_GUARD=true
  # ...nor its ls check, an exec whose answer only the session's shell keeps
  [ -n "${_HI_LS_OPTS:-}" ] || _HI_LS_OPTS=-
  # shellcheck source=./common/aliases.sh
  source "$_HI_ALIASES" >/dev/null 2>&1
  for e in ${_HI_EDITOR:-} "$@" $_HI_EDITORS; do
    ! _hi_list_has "${_HI_PLUGINS_OFF:-}" "${e/#helix/hx}" || continue
    type -P "$e" &>/dev/null || continue
    body="$(alias "$e" 2>/dev/null)"
    body="${body#alias "$e"=\'}"
    body="${body%\'}"
    printf '%s' "${body:-$e}"
    return 0
  done
  return 0
}

# The connect and disconnect lines are assembled by several writers that
# print no newline of their own - hi.sh's payload size, load()'s totals, and
# banner(). Whoever writes last closes it, so with the header off (no banner)
# this does.
function _hi_line_close() {
  [[ "${_HI_DISABLE_HEADER:-0}" == 1 ]] && printf '\n'
  return 0
}

# _hi_nano_glob <pattern> - adds the files <pattern> matches here to the
# caller's _hi_files; false when it matches none
function _hi_nano_glob() {
  local f n="${#_hi_files[@]}"
  # shellcheck disable=SC2086 # the glob is the point; the path holds no space
  for f in $1; do [[ -f "$f" ]] && _hi_files+=("$f"); done
  [[ "${#_hi_files[@]}" -gt "$n" ]]
}

# _hi_nano_fallback - restores the syntax includes the client dropped (their
# comments survive the strip): each again where its path matches files here,
# else the target's stock set under the first. Each `extendsyntax` stays in
# place, renamed to the case of a syntax defined here, or dropped. Rewritten
# from the comments each session, in the disposable tree only.
function _hi_nano_fallback() {
  local rc="${_HI_NANORC:-}" tag='# hi dropped: ' fb='include "/usr/share/nano/*.nanorc"'
  local l r p f adds="" own=$'\n' hit=""
  local -a _hi_files=()
  [[ -n "${_HI_CLEANUP:-}" && "$rc" == "$_HI_CLEANUP"/* && -f "$rc" ]] || return 0
  grep -q '^# hi dropped: include .*\.nanorc' "$rc" || return 0
  while IFS= read -r l || [[ -n "$l" ]]; do
    r="${l#"$tag"}"
    p="${r#"${r%%[![:space:]]*}"}"
    case "$p" in include[[:space:]]*) ;; *) continue ;; esac
    f="${p#include}"
    f="${f#"${f%%[![:space:]]*}"}"
    f="${f#[\"\']}"
    f="${f%%[\"\'[:space:]]*}"
    if [[ "$l" != "$r" ]]; then
      own="$own$r"$'\n'
      [[ "$f" == /* ]] && _hi_nano_glob "$f" && hit=1 && adds="$adds$r"
      adds="$adds"$'\n'
    elif [[ "$l" != "$fb" && "$own" != *$'\n'"$l"$'\n'* ]]; then
      [[ "$f" == \~/* ]] && f="$HOME/${f#??}"
      _hi_nano_glob "$f"
    fi
  done <"$rc"
  [[ -z "$hit" ]] && _hi_nano_glob '/usr/share/nano/*.nanorc' && adds="$fb$adds"
  HI_NANO_RC="$rc" HI_NANO_ADDS="$adds" HI_NANO_FB="$fb" awk '
function syn(s) { gsub(/"/, "", s); have[s] = 1; if (!(tolower(s) in low)) low[tolower(s)] = s }
BEGIN { split(ENVIRON["HI_NANO_ADDS"], add, "\n"); fb = ENVIRON["HI_NANO_FB"] }
FILENAME != ENVIRON["HI_NANO_RC"] { if ($1 == "syntax") syn($2); next }
/^# hi dropped: extendsyntax / { $0 = substr($0, 15) }
/^# hi dropped: include / { print; own[substr($0, 15)] = 1; if (add[++m] != "") print add[m]; next }
$0 == fb || ($0 in own) { next }
$1 == "syntax" { syn($2) }
$1 == "extendsyntax" && !($2 in have) {
  if (!(tolower($2) in low)) { print "# hi dropped: " $0; next }
  match($0, /extendsyntax[ \t]+[^ \t]+/)
  $0 = substr($0, 1, RSTART - 1) "extendsyntax " low[tolower($2)] substr($0, RSTART + RLENGTH)
}
{ print }' ${_hi_files[@]+"${_hi_files[@]}"} "$rc" >"$rc.hi"
  mv -f "$rc.hi" "$rc"
}

# _hi_fzf_opts_inline - an fzf before 0.47.0 reads no $FZF_DEFAULT_OPTS_FILE,
# so the carried fzfrc's options go into $FZF_DEFAULT_OPTS instead, ahead of
# any the environment already holds, which then override them as they would
# the file's. Comment lines are dropped: fzf takes none in the variable before
# 0.55.0. One fork, only where the file rode with its plugin on and the target
# has fzf.
function _hi_fzf_opts_inline() {
  local rc="${_HI_CONFIG_DIR:-}/fzfrc" v line opts=""
  [[ -n "${_HI_CONFIG_DIR:-}" && -f "$rc" ]] || return 0
  ! _hi_list_has "${_HI_PLUGINS_OFF:-}" fzf || return 0
  command -v fzf &>/dev/null || return 0
  v="$(fzf --version 2>/dev/null)" || return 0
  # "0.44.1 (debian)": 0.47 and later read the file themselves
  [[ "$v" =~ ^0\.([0-9]+)\. ]] && ((BASH_REMATCH[1] < 47)) || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    opts="$opts${opts:+ }$line"
  done <"$rc"
  [[ -n "$opts" ]] || return 0
  export FZF_DEFAULT_OPTS="$opts${FZF_DEFAULT_OPTS:+ $FZF_DEFAULT_OPTS}"
}

# _hi_lesskey_compile - a less before 582 reads no lesskey source file, only
# the binary file its own lesskey program writes, named by $LESSKEY. Where
# the target's less is that old and lesskey is beside it, the carried source
# is compiled into the session's tree; a source the old lesskey refuses is
# left alone. macOS's less ships no lesskey. Two forks, only where the file
# rode with its plugin on.
function _hi_lesskey_compile() {
  local src="${_HI_CONFIG_DIR:-}/lesskey" v re='^less ([0-9]+)'
  [[ -n "${_HI_CONFIG_DIR:-}" && -f "$src" ]] || return 0
  ! _hi_list_has "${_HI_PLUGINS_OFF:-}" less || return 0
  command -v lesskey &>/dev/null || return 0
  v="$(less --version 2>/dev/null)" || return 0
  # "less 530 (POSIX regular expressions)": 582 and later read the source
  [[ "$v" =~ $re ]] && ((BASH_REMATCH[1] < 582)) || return 0
  lesskey -o "$src.bin" "$src" >/dev/null 2>&1 || return 0
  export LESSKEY="$src.bin"
}

# _hi_needs_say - a carried file the target's tool is too old to read is
# ignored without a word, so the session says it: for each row of $_HI_NEEDS
# (wiring.sh's, from the plugins' `needs`: `<commands>|<version>|<file>`, a ;
# apart), the first of the commands the target has is asked its version, and
# one below the row's is named with the file. A fork a row, only where such a
# file rode. GLOSSARY: HI.63
function _hi_needs_say() {
  local rows="${_HI_NEEDS:+$_HI_NEEDS;}" r cmds need c v re='[0-9]+([.][0-9]+)+'
  while [[ -n "$rows" ]]; do
    r="${rows%%;*}"
    rows="${rows#*;}"
    cmds="${r%%|*}"
    r="${r#*|}"
    need="${r%%|*}"
    for c in $cmds; do
      command -v "$c" &>/dev/null || continue
      v="$("$c" --version 2>&1 </dev/null)" || true
      [[ "$v" =~ $re ]] && _hi_version_lt "${BASH_REMATCH[0]}" "$need" &&
        _hi_cecho "hi: $c ${BASH_REMATCH[0]} is older than the $need ${r#*|} needs, so it rode and is not read" "$YELLOW" >&2
      break
    done
  done
  return 0
}

# _hi_tree_watch [step [poll]] - the tree's last resort: a detached job that
# outlives this shell and removes the tree if both the exit hook and the
# bootstrap's trap were killed. It ignores the hangup and is killed by the
# hook. It is also a held tree's timer: it waits the hold window
# (_hi_keep_holds) or for hi.end, and leaves a tree a new session took (hi.pid
# changed). <step> defaults to $_HI_WATCH_STEP, else 60. GLOSSARY: HI.65
function _hi_tree_watch() {
  local pid="$$" step="${1:-${_HI_WATCH_STEP:-$_HI_WATCH_STEP_DEFAULT}}" poll="${2:-5}" limit=0 t0
  case "$step" in '' | 0* | *[!0-9]*) step="$_HI_WATCH_STEP_DEFAULT" ;; esac
  [ -n "${_HI_CLEANUP:-}" ] && [ -d "$_HI_CLEANUP" ] || return 0
  [ -z "${_hi_keep_tty:-}" ] || limit="${_hi_keep_limit:-0}"
  {
    (
      trap '' HUP
      trap 'kill "$!" 2>/dev/null; exit 0' TERM
      # the kept session's watcher ends itself with the shell (_hi_keep_watch)
      unset _hi_tree_watch_pid _hi_keep_watch_pid _hi_keep_tty
      while kill -0 "$pid" 2>/dev/null; do
        sleep "$step" &
        wait "$!"
      done
      if ((limit > 0)); then
        t0=$SECONDS
        while _hi_keep_claimed hi.held "$pid" 2 && [ ! -e "$_HI_ROOT/hi.end" ] && ((SECONDS - t0 < limit)); do
          sleep "$poll" &
          wait "$!"
        done
        _hi_keep_claimed hi.pid "$pid" 1 || exit 0
        [ ! -e "$_HI_ROOT/hi.held" ] || rm "$_HI_ROOT/hi.held" 2>/dev/null || exit 0
      fi
      [ ! -d "$_HI_CLEANUP" ] || clean_all
    ) </dev/null >/dev/null 2>&1 &
  } 2>/dev/null
  _hi_tree_watch_pid=$!
  disown "$_hi_tree_watch_pid" 2>/dev/null || true
}

# The client's version, left in the tree for a `hi` typed in the session,
# which inherits no $_HI_RELEASE (GLOSSARY: HI.47). Only into a tree this
# session may remove, never an install's.
function _hi_tree_version() {
  [[ -n "${_HI_RELEASE:-}" && -n "${_HI_CLEANUP:-}" && "$_HI_ROOT" == "$_HI_CLEANUP"/* ]] || return 0
  printf '%s\n' "$_HI_RELEASE" >"$_HI_ROOT/hi.version"
}

function load() {
  local start total
  start="$(_hi_now)"
  _hi_on_exit clean_all

  set +euo pipefail

  # the bootstrap's two clocks: sh has no floats, and an awk there is an exec
  case "${_HI_COPY_TIME:-}" in *' '*) _HI_COPY_TIME="$(_hi_elapsed "${_HI_COPY_TIME% *}" "${_HI_COPY_TIME#* }")" ;; esac
  # an ordinary ssh session can be kept from inside; an owner pane already is
  [ -z "${_HI_KEEP_AS:-}" ] || [ -n "${_HI_KEEP_MUX:-}" ] || _hi_keep_file >"$_HI_ROOT/hi.keep"
  _hi_keep_claim
  _hi_tree_version
  # a tree a dropped session left, taken by this connect (common/keep.sh's
  # _hi_keep_held), still has the directory that session was in
  local banner=Connected
  [ ! -s "$_HI_ROOT/hi.cwd" ] || [ -z "${_HI_KEEP_HOLD:-}" ] || banner=Resumed
  _hi_keep_tty=""
  [ ! -e "$_HI_ROOT/hi.end" ] && [ ! -e "$_HI_ROOT/hi.hold" ] || rm -f "$_HI_ROOT/hi.end" "$_HI_ROOT/hi.hold"
  if _hi_keep_holds; then
    _hi_keep_tty=1
    if [ -n "${_HI_KEEP_HOLD:-}" ]; then
      printf '%s\n' "$_HI_KEEP_HOLD" >"$_HI_ROOT/hi.hold"
      printf '%s\n' "$PWD" >"$_HI_ROOT/hi.cwd"
    fi
  fi

  # connect (the client's leg) plus copy (this one), each measured wholly on
  # one machine, since clock skew makes a client/target subtraction
  # meaningless. `load` is not in it - this prints before that leg starts. It
  # continues the size hi.sh printed with no newline, so the total has to
  # widen $_HI_CONNECT_PREFIX or the banner's fill come out wrong.
  total="$(_hi_sum "${_HI_CONNECT_TIME:-0}" "${_HI_COPY_TIME:-0}")"
  # a kept session's owner pane (GLOSSARY: HI.65) opens on an empty line: the
  # size hi.sh printed stayed outside the multiplexer
  [ -z "${_HI_KEEP_NAME:-}" ] || printf '%s' "${_HI_CONNECT_PREFIX:-}"
  _hi_cecho " | ${total}s" "$NC" 1
  [[ "${_HI_DISABLE_HEADER:-0}" == 1 ]] || hi_header "$banner" "" "${_HI_CONNECT_PREFIX:-} | ${total}s"

  _hi_nano_fallback
  # Only where vim or nvim is (VIMINIT breaks a bare vi) and the rc rode with
  # its plugin on. nvim reads $VIMINIT too and sources .lua as lua, so each
  # editor opens its own rc even from a bare $EDITOR.
  local vimrc="" nvimrc=""
  ! _hi_list_has "${_HI_PLUGINS_OFF:-}" vim && [[ -f "${_HI_VIMRC:-}" ]] && command -v vim &>/dev/null && vimrc="$_HI_VIMRC"
  ! _hi_list_has "${_HI_PLUGINS_OFF:-}" nvim && [[ -f "${_HI_NVIMRC:-}" ]] && command -v nvim &>/dev/null && nvimrc="$_HI_NVIMRC"
  if [[ -n "$vimrc" && -n "$nvimrc" ]]; then
    export VIMINIT="let \$MYVIMRC = has('nvim') ? '$nvimrc' : '$vimrc' | source \$MYVIMRC"
  elif [[ -n "$vimrc$nvimrc" ]]; then
    export VIMINIT="let \$MYVIMRC='$vimrc$nvimrc' | source \$MYVIMRC"
  fi
  _hi_fzf_opts_inline
  _hi_lesskey_compile
  # $EDITOR, $VISUAL, and $SUDO_EDITOR: an alias reaches an interactive
  # prompt and nothing else, so `git commit`, `crontab -e`, and `sudo -e`
  # would still open whatever vi the target has. The client's own two stay
  # two - each tried first for its own variable, the other next - and
  # sudo -e takes $EDITOR's.
  local editor visual
  editor="$(_hi_session_editor "${_HI_CLIENT_EDITOR:-}" "${_HI_CLIENT_VISUAL:-}")"
  [[ "${_HI_CLIENT_EDITOR:-}" == "${_HI_CLIENT_VISUAL:-}" ]] && visual="$editor" || visual="$(_hi_session_editor "${_HI_CLIENT_VISUAL:-}" "${_HI_CLIENT_EDITOR:-}")"
  [[ -n "$editor" ]] && export EDITOR="$editor" SUDO_EDITOR="$editor"
  [[ -n "$visual" ]] && export VISUAL="$visual"
  # the greeting and its three timers are a line of their own, shown while
  # `greeting` is in the order, header on or off; spelled out rather than
  # _hi_order_has, since header.sh stays home with the header off
  local shell greeting color
  local -a cells
  _hi_session_shell shell
  if [[ " ${_HI_HEADER_ORDER:-$_HI_HEADER_ORDER_DEFAULT} " == *" greeting "* ]]; then
    case "$shell" in
    fish) greeting="fish shell! :^)" color="$GREEN" ;;
    zsh) greeting="zsh shell! :)" color="$PURPLE" ;;
    *) greeting="bash today" color="$BRBLUE" ;;
    esac
    cells=("${BRCYAN}hi loaded: $color$greeting" "init: ${_HI_CONNECT_TIME:--1}s" "copy: ${_HI_COPY_TIME:--1}s"
      "load: $(_hi_elapsed "$start" "$(_hi_now)")s")
    # a header row, wrapped and closed like the ones above it; with the header
    # off this line continues hi.sh's, whose width is not known here, so it
    # runs on
    if [[ "${_HI_DISABLE_HEADER:-0}" != 1 ]]; then
      header_row "${cells[@]}"
    else
      printf '%b' "${cells[@]/#/$NC | }" "$NC\n"
    fi
  else
    _hi_line_close
  fi
  _hi_needs_say

  local shell_ec
  local -a shell_cmd=()
  _hi_session_rc_setup
  _hi_session_shell_cmd "$shell"
  _hi_keep_panes "${shell_cmd[@]}"
  _hi_keep_watch
  _hi_tree_watch
  while :; do
    shell_ec=0
    "${shell_cmd[@]}" || shell_ec=$?
    _hi_keep_stays || break
  done

  # The shell's last prompt mark was C - `exit` is a command like any other -
  # and the D closing the pair never came, since the shell is gone. A terminal
  # tracking OSC 133 is left "inside a command" until the next D, and Konsole
  # turns the up arrow into a left arrow while it waits.
  printf '\e]133;D;%s\a' "$shell_ec"

  local size dur
  size="$(_hi_du_size "$_HI_ROOT")"
  # $start is load()'s entry, so this is the whole session, not the setup the
  # "load:" line above timed
  _hi_human_duration "$(_hi_elapsed "$start" "$(_hi_now)")" dur
  _hi_cecho " $size | session: $dur" "$NC" 1
  [[ "${_HI_DISABLE_HEADER:-0}" == 1 ]] || hi_footer Disconnected "$BRRED" " $size | session: $dur"
  _hi_line_close
  exit "$shell_ec"
}

# every function above is parsed; the command line after this file is not
[ "$_hi_load_aliases" = 0 ] || shopt -s expand_aliases
unset _hi_load_aliases
