#!/usr/bin/env bash
# Unit tests for scripts/rc.sh - the code that owns the lines hi writes into a
# user's real shell rc files. Nothing here touches the tester's own rc files:
# rc.sh builds $_HI_RC_TABLE at source time from paths derived off $HOME, so
# every case runs in a child bash whose $HOME is a throwaway directory and
# re-sources core.sh + rc.sh there. The single-quoted child scripts are the
# *child's* to expand (SC2016).
# GLOSSARY: HI.34
# shellcheck disable=SC2329,SC2016
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

# _hi_rc_in <home> <env NAME=VALUE...> -- <fn> [args...] - run one rc.sh
# function in a child bash rooted at <home>. The child re-derives every rc
# path from that $HOME; stdout is squelched (the functions narrate), stderr
# kept for a real failure.
# _hi_rc_probe <silent|output> <home> <env...> -- <args...> - the rc.sh case
# rig both _hi_rc_in and _hi_rc_out run: a fabricated $HOME and
# $XDG_CONFIG_HOME (the latter follows the former - the harness points it at
# a throwaway, and fish's rc lives under it), every shell wanted
# ($_HI_SHELLS=all, which a case about the choice overrides), $_HI_RC_PRELUDE eval'd after
# the sources for a case that has to stage a box (a shell that is not there,
# a platform this is not), then <args...>. <silent> discards stdout, for
# _hi_rc_in's callers, which read the filesystem instead; <output> captures
# stdout+stderr combined, for _hi_rc_out's.
function _hi_rc_probe() {
  local capture="$1" home="$2"
  shift 2
  local -a envs=()
  while [ "${1:-}" != -- ]; do
    envs+=("$1")
    shift
  done
  shift
  mkdir -p "$home"
  local script="$_HI_RC_SOURCES"'
    eval "${_HI_RC_PRELUDE:-}"
    "$@"'
  if [ "$capture" = silent ]; then
    env HOME="$home" XDG_CONFIG_HOME="$home/.config" _HI_SHELLS=all ${envs[@]+"${envs[@]}"} bash -c "$script" rc_probe "$@" >/dev/null
  else
    env HOME="$home" XDG_CONFIG_HOME="$home/.config" _HI_SHELLS=all ${envs[@]+"${envs[@]}"} bash -c "$script" rc_probe "$@" 2>&1
  fi
}

function _hi_rc_in() { _hi_rc_probe silent "$@"; }

# what every child script starts with: the files rc.sh runs on
_HI_RC_SOURCES='source "$_HI_HOME/say-hi/common/core.sh"
source "$_HI_HOME/say-hi/scripts/lib.sh"
source "$_HI_HOME/say-hi/scripts/table.sh"
source "$_HI_HOME/say-hi/scripts/rc.sh"'

# every roster shell "installed", whatever this box has: the roster cases
# are about the lines, not about which shells are here
_HI_RC_ALL='rc_shell_present() { return 0; }'

function test_config_shell_fresh_write() {
  local home="$_HI_WORKDIR/fresh"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' '' 'source b' || _hi_why home || return 1
  grep -qF 'export A=1' "$home/.bashrc" || _hi_why home || return 1
  grep -qF 'source b' "$home/.bashrc" || _hi_why home || return 1
  # two lines tagged; the empty argument contributed nothing
  _hi_prints 2 grep -cF "$_HI_MARKER" "$home/.bashrc"
}

function test_config_shell_is_idempotent() {
  local home="$_HI_WORKDIR/idem" before
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  before="$(cat "$home/.bashrc")"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  _hi_prints "$before" cat "$home/.bashrc"
}

function test_config_shell_repairs_stale_lines() {
  local home="$_HI_WORKDIR/repair"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export OLD=1' || _hi_why home || return 1
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export NEW=1' || _hi_why home || return 1
  grep -qF 'export NEW=1' "$home/.bashrc" || _hi_why home || return 1
  ! grep -qF 'export OLD=1' "$home/.bashrc" || _hi_why home
}

function test_config_shell_preserves_foreign_lines() {
  local home="$_HI_WORKDIR/foreign"
  mkdir -p "$home"
  printf 'echo mine\n' >"$home/.bashrc"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  grep -qF 'echo mine' "$home/.bashrc" || _hi_why home || return 1
  grep -qF 'export A=1' "$home/.bashrc" || _hi_why home
}

# the backup is one-time and pre-hi: taken on the first write to a non-empty
# file, never overwritten by later rewrites
function test_config_shell_one_time_backup() {
  local home="$_HI_WORKDIR/backup"
  mkdir -p "$home"
  printf 'echo original\n' >"$home/.bashrc"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  _hi_prints "echo original" cat "$home/.bashrc.hi-orig" || return 1
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export B=2' || _hi_why home || return 1
  _hi_prints "echo original" cat "$home/.bashrc.hi-orig"
}

function test_config_shell_no_backup_of_an_empty_file() {
  local home="$_HI_WORKDIR/nobackup"
  mkdir -p "$home"
  : >"$home/.bashrc"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  [ ! -e "$home/.bashrc.hi-orig" ] || _hi_why home
}

# the block goes at the end, after whatever the file already had
function test_config_shell_appends_at_the_end() {
  local got
  local home="$_HI_WORKDIR/appends"
  mkdir -p "$home"
  printf 'first line\n' >"$home/.bashrc"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  got="$(tail -1 "$home/.bashrc")"
  [[ "$got" == *'export A=1'* ]] || _hi_why got home
}

function test_config_shell_preserves_the_mode() {
  local home="$_HI_WORKDIR/mode" before
  mkdir -p "$home"
  printf 'content\n' >"$home/.bashrc"
  chmod 640 "$home/.bashrc"
  before="$(_hi_mode_string "$home/.bashrc")"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  _hi_prints "$before" _hi_mode_string "$home/.bashrc"
}

# a dotfile manager's hardlinked ~/.bashrc must not be severed by a mv
function test_config_shell_preserves_hardlinks() {
  local home="$_HI_WORKDIR/hardlink"
  mkdir -p "$home"
  printf 'content\n' >"$home/.bashrc"
  ln "$home/.bashrc" "$home/twin"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  grep -qF 'export A=1' "$home/twin" || _hi_why home
}

# a rewrite refused after the append probe passed (an append-only file) is
# said the same way, lines to add and all, with the file as it was
function test_config_shell_reports_a_refused_rewrite() {
  local got
  local home="$_HI_WORKDIR/refused" out rc=0
  mkdir -p "$home"
  printf 'echo mine\n' >"$home/.bashrc"
  out="$(_hi_rc_out "$home" _HI_RC_PRELUDE='_hi_write_back() { command rm -f "$1"; return 1; }' -- \
    config_shell bashrc "$home/.bashrc" 'export A=1')" || rc=$?
  got="$(cat "$home/.bashrc")"
  [ "$rc" -eq 1 ] &&
    [[ "$out" == *"can't write $home/.bashrc - left as it was"* && "$out" == *"   export A=1"* ]] &&
    [[ "$out" != *"updated"* ]] &&
    [ "$got" = "echo mine" ] || _hi_why got rc out home
}

# a formatter that pads a comment column to its widest line (shfmt) changes
# none of hi's lines: the block reads as current, and the file stays as the
# formatter left it
function test_config_shell_takes_a_realigned_block_as_current() {
  local home="$_HI_WORKDIR/realigned" before out
  local src='[[ $- == *i* && -r "/x/say-hi/bashrc" ]] && source "/x/say-hi/bashrc"'
  mkdir -p "$home"
  printf '%-71s %s\n%s %s\n' 'export _HI_HOME="/x"' "$_HI_MARKER" "$src" "$_HI_MARKER" >"$home/.bashrc"
  before="$(cat "$home/.bashrc")"
  out="$(_hi_rc_out "$home" -- config_shell bashrc "$home/.bashrc" 'export _HI_HOME="/x"' "$src")" || _hi_why out home || return 1
  [[ "$out" == *"up to date"* ]] || _hi_why out home || return 1
  _hi_prints "$before" cat "$home/.bashrc"
}

# the formatter itself, over an installed .bashrc with a comment of the
# user's beside it and over a settings block with a line past the pad: an
# install reads both as current and leaves them as shfmt wrote them, and
# doctor's reader calls the rc's block the one this tree writes
function test_a_shfmt_run_leaves_the_lines_current() {
  local home="$_HI_WORKDIR/shfmt" out form
  local order="export _HI_HEADER_ORDER='identity containers git time'"
  mkdir -p "$home"
  printf 'echo mine # a comment\n' >"$home/.bashrc"
  _hi_rc_in "$home" _HI_UNAME=Linux _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  _hi_rc_in "$home" -- config_shell settings "$home/settings.sh" '# say-hi settings 7' "$order" 'export _HI_MAX_WIDTH=80' ||
    _hi_why home || return 1
  cp "$home/.bashrc" "$home/bashrc.hi"
  cp "$home/settings.sh" "$home/settings.hi"
  shfmt -i 2 -ci -ln bash -w "$home/.bashrc" "$home/settings.sh" || _hi_why home || return 1
  ! cmp -s "$home/.bashrc" "$home/bashrc.hi" && ! cmp -s "$home/settings.sh" "$home/settings.hi" ||
    _hi_because "shfmt changed nothing, so this proves nothing"$'\n'"$(cat "$home/.bashrc" "$home/settings.sh")" || return 1
  cp "$home/.bashrc" "$home/bashrc.fmt"
  cp "$home/settings.sh" "$home/settings.fmt"
  out="$(_hi_rc_out "$home" _HI_UNAME=Linux _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines)" || _hi_why out home || return 1
  [[ "$out" == *"bashrc up to date"* ]] && cmp -s "$home/.bashrc" "$home/bashrc.fmt" || _hi_why out home || return 1
  out="$(_hi_rc_out "$home" -- config_shell settings "$home/settings.sh" '# say-hi settings 7' "$order" 'export _HI_MAX_WIDTH=80')" ||
    _hi_why out home || return 1
  [[ "$out" == *"settings up to date"* ]] && cmp -s "$home/settings.sh" "$home/settings.fmt" || _hi_why out home || return 1
  form="$(_hi_rc_out "$home" _HI_RC_PRELUDE='bash_form() {
      local row s t d f
      for row in "${_HI_RC_TABLE[@]}"; do
        IFS="|" read -r s _ t _ _ d <<<"$row"
        [ "$s" = bash ] || continue
        rc_block_form f "$s" "$t" "$d" "$HOME/.bashrc"
        printf %s "$f"
      done
    }' -- bash_form)" || _hi_why form home || return 1
  [ "$form" = written ] || _hi_because "form: $form"$'\n'"$(cat "$home/.bashrc")"
}

function test_strip_marker_removes_only_hi_lines() {
  local home="$_HI_WORKDIR/strip"
  mkdir -p "$home"
  printf 'echo mine\n' >"$home/.bashrc"
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  _hi_rc_in "$home" -- strip_marker bashrc "$home/.bashrc" || _hi_why home || return 1
  ! grep -qF "$_HI_MARKER" "$home/.bashrc" || _hi_why home _HI_MARKER || return 1
  grep -qF 'echo mine' "$home/.bashrc" || _hi_why home
}

function test_strip_marker_missing_file_is_fine() {
  local home="$_HI_WORKDIR/stripnone"
  _hi_rc_in "$home" -- strip_marker bashrc "$home/.bashrc" || _hi_why home || return 1
  [ ! -e "$home/.bashrc" ] || _hi_why home
}

# each dialect, and a tree at $HOME still states itself: nothing defaults to
# $HOME (GLOSSARY: HI.33)
function test_tmpdir_line_dialects() {
  local got
  local home="$_HI_WORKDIR/tmpdirline"
  got="$(_hi_rc_out "$home" -- eval 'tmpdir_line fish /custom; echo; tmpdir_line sh /custom; echo
    _HI_HOME="$HOME" tmpdir_line sh')"
  [ "$got" = "set -gx _HI_HOME \"/custom\"
export _HI_HOME=\"/custom\"
export _HI_HOME=\"$home\"" ] || _hi_why got home
}

# a tree called anything but say-hi is named by itself, _HI_ROOT, in both
# dialects, and its rc line sources through that name (HI.33)
function test_tmpdir_line_names_an_odd_tree_by_its_root() {
  local got
  local home="$_HI_WORKDIR/oddtree"
  got="$(_hi_rc_out "$home" _HI_RC_PRELUDE='odd_lines() {
      _HI_ROOT="$1" _HI_HOME="${1%/*}"
      tmpdir_line fish
      printf "\n"
      tmpdir_line sh
      printf "\n"
      rc_lines bash "$1/common/bash.sh" sh
    }' -- odd_lines "$home/hi-tools")"
  [ "$got" = "set -gx _HI_ROOT \"$home/hi-tools\"
export _HI_ROOT=\"$home/hi-tools\"
export _HI_ROOT=\"$home/hi-tools\"
[[ \$- == *i* && -r \"$home/hi-tools/common/bash.sh\" ]] && source \"$home/hi-tools/common/bash.sh\"" ] || _hi_why got home
}

# the roster loop: every local shell's rc gets its marker block, in its own
# dialect, and bash its interactive-only condition
function test_install_rc_lines_covers_the_roster() {
  local home="$_HI_WORKDIR/roster"
  mkdir -p "$home/.config/fish"
  _hi_rc_in "$home" _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines || _hi_why home _HI_RC_ALL || return 1
  local f
  for f in .bashrc .zshrc .config/fish/config.fish; do
    grep -qF "$_HI_MARKER" "$home/$f" || _hi_why home f _HI_MARKER || return 1
    # sh spells it `export _HI_HOME="..."`, fish `set -gx _HI_HOME "..."`
    grep -qF '_HI_HOME' "$home/$f" || _hi_why home f || return 1
  done
  grep -qF '[[ $- == *i* && -r ' "$home/.bashrc" || _hi_why home || return 1
  ! grep -qF '[[ $- ' "$home/.zshrc" || _hi_why home || return 1
  grep -qF 'if status is-interactive' "$home/.config/fish/config.fish" || _hi_why home || return 1
  grep -qF 'set -gx _HI_HOME' "$home/.config/fish/config.fish" || _hi_why home
}

# A non-interactive bash that reads ~/.bashrc (ssh host cmd, scp, rsync)
# skips hi and still runs every line below hi's block - which a `return`
# there ended - and an install over that older `return` line replaces it
function test_install_bash_line_leaves_the_rest_of_bashrc() {
  local home="$_HI_WORKDIR/below" out
  mkdir -p "$home"
  printf '%-45s %s\n' '[[ $- != *i* ]] && return' "$_HI_MARKER" >"$home/.bashrc"
  _hi_rc_in "$home" _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  ! grep -qF '&& return' "$home/.bashrc" || _hi_why home || return 1
  printf 'echo BELOW\n' >>"$home/.bashrc"
  out="$(env -i HOME="$home" PATH="$PATH" bash -c '. ~/.bashrc; echo "${_hi_core_loaded-}"' 2>&1 </dev/null)"
  [ "$out" = BELOW ] || _hi_why out
}

function test_strip_rc_lines_restores_the_originals() {
  local got got2 got3
  local home="$_HI_WORKDIR/inverse"
  mkdir -p "$home/.config/fish"
  printf 'echo bash-mine\n' >"$home/.bashrc"
  printf 'echo zsh-mine\n' >"$home/.zshrc"
  printf 'echo fish-mine\n' >"$home/.config/fish/config.fish"
  _hi_rc_in "$home" _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines || _hi_why home _HI_RC_ALL || return 1
  _hi_rc_in "$home" -- strip_rc_lines || _hi_why home || return 1
  got="$(cat "$home/.bashrc")"
  got2="$(cat "$home/.zshrc")"
  got3="$(cat "$home/.config/fish/config.fish")"
  [ "$got" = "echo bash-mine" ] && [ "$got2" = "echo zsh-mine" ] && [ "$got3" = "echo fish-mine" ] || _hi_why got got2 got3 home
}

# a shell that is not here gets no rc file invented for it
function test_install_rc_lines_skips_an_absent_shell() {
  local home="$_HI_WORKDIR/bash-only"
  _hi_rc_in "$home" _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  grep -qF "$_HI_MARKER" "$home/.bashrc" &&
    [ ! -e "$home/.zshrc" ] && [ ! -e "$home/.config/fish/config.fish" ] || _hi_why home _HI_MARKER
}

# with no --shell: the login shell and any shell with an rc already. The rest
# are left alone, and named
function test_install_rc_lines_wires_the_shells_in_use() {
  local home="$_HI_WORKDIR/in-use" out
  mkdir -p "$home"
  printf 'echo zsh-mine\n' >"$home/.zshrc"
  out="$(_hi_rc_out "$home" _HI_SHELLS= SHELL=/bin/bash _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines)" || _hi_why home _HI_RC_ALL || return 1
  grep -qF "$_HI_MARKER" "$home/.bashrc" && grep -qF "$_HI_MARKER" "$home/.zshrc" &&
    [ ! -e "$home/.config/fish/config.fish" ] && [[ "$out" == *"--shell fish wires it"* ]] || _hi_why home out _HI_MARKER
}

# ...--shell names them instead...
function test_install_rc_lines_takes_a_shell_list() {
  local home="$_HI_WORKDIR/shell-list"
  _hi_rc_in "$home" _HI_SHELLS=fish SHELL=/bin/bash _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines || _hi_why home _HI_RC_ALL || return 1
  { [ ! -e "$home/.bashrc" ] && grep -qF "$_HI_MARKER" "$home/.config/fish/config.fish"; } || _hi_why home _HI_MARKER
}

# ...and a login shell hi does not wire, in a home with no rc, gets them all
function test_install_rc_lines_falls_back_to_every_shell() {
  local home="$_HI_WORKDIR/shell-none"
  _hi_rc_in "$home" _HI_SHELLS= SHELL=/bin/ksh _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines || _hi_why home _HI_RC_ALL || return 1
  { grep -qF "$_HI_MARKER" "$home/.bashrc" && grep -qF "$_HI_MARKER" "$home/.zshrc"; } || _hi_why home _HI_MARKER
}

# a tree that is gone costs a shell nothing: the source tests for its file
function test_rc_lines_survive_a_missing_tree() {
  local home="$_HI_WORKDIR/gone" out
  mkdir -p "$home"
  _hi_rc_out "$home" -- rc_lines zsh /nowhere/say-hi/common/zsh.zsh sh | tail -n +2 >"$home/rc"
  out="$(bash -c '. "$1"; echo STILL' _ "$home/rc" 2>&1)"
  [ "$out" = STILL ] || _hi_why out
}

# the portable block leaves $HOME to the shell, looks for the tree where a
# clone or a package puts one, this install's own place first when it is
# neither, and names it through the $_HI_HOME that found
function test_rc_lines_portable_spells_home() {
  local home="$_HI_WORKDIR/portable"
  local got
  got="$(_hi_rc_out "$home" -- eval '_HI_HOME="$HOME/opt"
    rc_lines bash "$_HI_HOME/say-hi/common/bash.sh" sh portable')"
  [ "$got" = 'for _hi_d in "$HOME/opt" "$HOME" /usr/local/share /usr/share /opt/homebrew/opt/say-hi/libexec /usr/local/opt/say-hi/libexec /home/linuxbrew/.linuxbrew/opt/say-hi/libexec; do [ -r "$_hi_d/say-hi/common/bash.sh" ] && export _HI_HOME="$_hi_d" && break; done; unset _hi_d
[[ $- == *i* && -r "$_HI_HOME/say-hi/common/bash.sh" ]] && source "$_HI_HOME/say-hi/common/bash.sh"' ] || _hi_why got home
}

# ...the same lines from a clone in $HOME, from a package, and from Homebrew
# under a default prefix, so one rc serves all three machines; sourced, they
# find the tree that is there and leave nothing else behind
function test_rc_lines_portable_is_one_block_for_every_install() {
  local home="$_HI_WORKDIR/portable-same" a b c out
  a="$(_hi_rc_out "$home" _HI_RC_PRELUDE='_HI_HOME="$HOME"' -- rc_lines zsh "$home/say-hi/common/zsh.zsh" sh portable)" || _hi_why home || return 1
  b="$(_hi_rc_out "$home" _HI_RC_PRELUDE='_HI_HOME=/usr/share' -- rc_lines zsh /usr/share/say-hi/common/zsh.zsh sh portable)" || _hi_why home || return 1
  c="$(_hi_rc_out "$home" _HI_RC_PRELUDE='_HI_HOME=/home/linuxbrew/.linuxbrew/opt/say-hi/libexec' -- \
    rc_lines zsh /home/linuxbrew/.linuxbrew/opt/say-hi/libexec/say-hi/common/zsh.zsh sh portable)" || _hi_why home || return 1
  [ -n "$a" ] && [ "$a" = "$b" ] && [ "$a" = "$c" ] || _hi_because "clone: $a / package: $b / brew: $c" || return 1
  mkdir -p "$home/say-hi/common"
  printf 'printf LOADED\n' >"$home/say-hi/common/zsh.zsh"
  printf '%s\n' "$a" >"$home/rc"
  out="$(HOME="$home" bash -c 'unset _HI_HOME; . "$HOME/rc"; printf "|%s|%s" "$_HI_HOME" "${_hi_d-gone}"')"
  [ "$out" = "LOADED|$home|gone" ] || _hi_because "sourced: $out"
}

# ...fish's block looks in the same places
function test_rc_lines_portable_fish_looks_in_the_same_places() {
  local home="$_HI_WORKDIR/portable-fish" out
  out="$(_hi_rc_out "$home" _HI_RC_PRELUDE='_HI_HOME="$HOME"' -- rc_lines fish "$home/say-hi/common/config.fish" fish portable)" || _hi_why home || return 1
  [[ "$out" == 'for _hi_d in "$HOME" /usr/local/share /usr/share /opt/homebrew/opt/say-hi/libexec /usr/local/opt/say-hi/libexec /home/linuxbrew/.linuxbrew/opt/say-hi/libexec'$'\n''  if test -r "$_hi_d/say-hi/common/config.fish"'$'\n'* ]] || _hi_because "fish's block: $out"
}

# older_block <form>: an rc carrying rc_lines' <form> block for bash, then
# what rc_block_form calls it
_HI_RC_OLDER='_HI_HOME="$HOME"
  older_block() {
    local -a l
    local b f
    _hi_read_lines l < <(rc_lines bash "$HOME/say-hi/common/bash.sh" sh "$1")
    rc_tagged b "${l[@]}"
    printf %s "$b" >"$HOME/.bashrc"
    rc_block_form f bash "$HOME/say-hi/common/bash.sh" sh "$HOME/.bashrc"
    printf %s "$f"
  }'

# ...and the blocks --print-rc handed out earlier still read as wired, so an
# install leaves a managed rc alone: the one from before it looked...
function test_rc_block_form_knows_the_older_portable_block() {
  local home="$_HI_WORKDIR/portable-old" form
  mkdir -p "$home"
  form="$(_hi_rc_out "$home" _HI_RC_PRELUDE="$_HI_RC_OLDER" -- older_block legacy)" || _hi_why home _HI_RC_OLDER || return 1
  [ "$form" = portable ] || _hi_because "form: $form" || return 1
  grep -qF 'export _HI_HOME="$HOME"' "$home/.bashrc" || _hi_why home
}

# ...and the one from before it looked where Homebrew installs
function test_rc_block_form_knows_the_block_from_before_homebrew() {
  local home="$_HI_WORKDIR/portable-prebrew" form
  mkdir -p "$home"
  form="$(_hi_rc_out "$home" _HI_RC_PRELUDE="$_HI_RC_OLDER" -- older_block prebrew)" || _hi_why home _HI_RC_OLDER || return 1
  [ "$form" = portable ] || _hi_because "form: $form" || return 1
  grep -qF 'for _hi_d in "$HOME" /usr/local/share /usr/share; do' "$home/.bashrc" || _hi_why home
}

# ...and fish's, from when its floor was 3.4
function test_rc_block_form_knows_the_fish_block_from_before_the_floor_moved() {
  local home="$_HI_WORKDIR/portable-fish-floor" form
  mkdir -p "$home"
  form="$(_hi_rc_out "$home" _HI_RC_PRELUDE='_HI_HOME="$HOME"
    old_fish() {
      local -a l
      local b f
      _hi_read_lines l < <(rc_lines fish "$HOME/say-hi/common/config.fish" fish prebrew)
      rc_tagged b "${l[@]}"
      printf %s "$b" | sed "s/(\[3-9\]/([4-9]/;s/fish 3\.3/fish 3.4/" >"$HOME/config.fish"
      rc_block_form f fish "$HOME/say-hi/common/config.fish" fish "$HOME/config.fish"
      printf %s "$f"
    }' -- old_fish)" || _hi_why home || return 1
  [ "$form" = portable ] || _hi_because "form: $form" || return 1
  grep -qF 'fish 3.4 or newer' "$home/config.fish" || _hi_why home
}

# ...and the block shfmt split: the probe's `unset _hi_d` on a line of its
# own with the tag, its `for` line left untagged. An install over it from
# another tree leaves no piece of it, and the user's lines where they were
function test_rc_block_form_knows_a_split_probe() {
  local home="$_HI_WORKDIR/split-probe" form got first
  mkdir -p "$home"
  form="$(_hi_rc_out "$home" _HI_RC_PRELUDE='_HI_HOME="$HOME"
    split_block() {
      local -a l
      local f
      _hi_read_lines l < <(rc_lines bash "$HOME/say-hi/common/bash.sh" sh portable)
      printf "echo mine\n%s\n%-80s %s\n%s %s\n" "${l[0]%; unset _hi_d}" "unset _hi_d" "$_HI_MARKER" \
        "${l[1]}" "$_HI_MARKER" >"$HOME/.bashrc"
      rc_block_form f bash "$HOME/say-hi/common/bash.sh" sh "$HOME/.bashrc"
      printf %s "$f"
    }' -- split_block)" || _hi_why home || return 1
  [ "$form" = portable ] || _hi_because "form: $form"$'\n'"$(cat "$home/.bashrc")" || return 1
  _hi_rc_in "$home" -- config_shell bashrc "$home/.bashrc" 'export B=1' || _hi_why home || return 1
  got="$(grep -c _hi_d "$home/.bashrc")" || true
  first="$(head -1 "$home/.bashrc")"
  [ "$got" = 0 ] && [ "$first" = 'echo mine' ] || _hi_why got first home
}

# A Homebrew keg is named through the opt link brew keeps on the current
# one, in the _HI_HOME line and the source under it; a keg that link does not
# lead to keeps its own path
function test_rc_home_names_a_keg_through_opt() {
  local home="$_HI_WORKDIR/keg" brew keg opt out
  brew="$home/brew"
  keg="$brew/Cellar/say-hi/1.2.3/libexec"
  opt="$brew/opt/say-hi/libexec"
  mkdir -p "$keg/say-hi" "$brew/Cellar/say-hi/1.2.2/libexec/say-hi" "$brew/opt"
  ln -s ../Cellar/say-hi/1.2.3 "$brew/opt/say-hi"
  out="$(_hi_rc_out "$home" _HI_RC_PRELUDE='keg_lines() {
      _HI_HOME="$1"
      tmpdir_line fish
      printf "\n"
      rc_lines zsh "$_HI_HOME/say-hi/common/zsh.zsh" sh
    }' -- keg_lines "$keg")" || _hi_why home keg || return 1
  [ "$out" = "set -gx _HI_HOME \"$opt\"
export _HI_HOME=\"$opt\"
[ -r \"$opt/say-hi/common/zsh.zsh\" ] && source \"$opt/say-hi/common/zsh.zsh\"" ] || _hi_because "the current keg ($keg): $out" || return 1
  # a tree at the keg's own root, no libexec/ under it: the opt link itself
  keg="$brew/Cellar/say-hi/1.2.3"
  out="$(_hi_rc_out "$home" _HI_RC_PRELUDE='keg_line() {
      _HI_HOME="$1"
      tmpdir_line sh
    }' -- keg_line "$keg")" || _hi_why home keg || return 1
  [ "$out" = "export _HI_HOME=\"$brew/opt/say-hi\"" ] || _hi_because "a keg's root ($keg): $out" || return 1
  keg="$brew/Cellar/say-hi/1.2.2/libexec"
  out="$(_hi_rc_out "$home" _HI_RC_PRELUDE='keg_line() {
      _HI_HOME="$1"
      tmpdir_line sh
    }' -- keg_line "$keg")" || _hi_why home keg || return 1
  [ "$out" = "export _HI_HOME=\"$keg\"" ] || _hi_because "a keg opt/say-hi does not lead to ($keg): $out"
}

# --print-rc prints that block and writes no rc file; once it is in the rc,
# an install leaves it alone and says so. Not Darwin: there the bash_profile
# line is printed too, and this reads the output back as one block
function test_print_rc_writes_nothing_and_its_block_is_kept() {
  local home="$_HI_WORKDIR/print-rc" out
  out="$(_hi_rc_out "$home" _HI_UNAME=Linux _HI_RC_PRINT=1 _HI_SHELLS=bash _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines)" || _hi_why home _HI_RC_ALL || return 1
  [ ! -e "$home/.bashrc" ] && [[ "$out" == *"Lines for bashrc"* && "$out" == *'&& -r "$_HI_HOME/say-hi/common/bash.sh" ]]'* ]] || _hi_why home out || return 1
  printf '%s\n' "$out" | grep -F "$_HI_MARKER" >"$home/.bashrc"
  cp "$home/.bashrc" "$home/printed"
  out="$(_hi_rc_out "$home" _HI_UNAME=Linux _HI_SHELLS=bash _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines)" || _hi_why home _HI_RC_ALL || return 1
  cmp -s "$home/.bashrc" "$home/printed" && [[ "$out" == *"carries the --print-rc block"* ]] || _hi_why home out || return 1
  out="$(_hi_rc_out "$home" _HI_UNAME=Linux _HI_RC_PRINT=1 _HI_SHELLS=bash _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines)" || _hi_why home _HI_RC_ALL || return 1
  [[ "$out" == *"has them already"* ]] || _hi_why out
}

# --shell narrows a print to the shells it names: an rc that carries hi's
# lines already is rewritten by an install, and not printed for
function test_print_rc_prints_only_the_shells_named() {
  local home="$_HI_WORKDIR/print-rc-named" out
  mkdir -p "$home/.config/fish"
  printf 'true %s\n' "$_HI_MARKER" | tee "$home/.bashrc" "$home/.zshrc" >"$home/.config/fish/config.fish"
  out="$(_hi_rc_out "$home" _HI_UNAME=Darwin _HI_RC_PRINT=1 _HI_SHELLS=zsh _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines)" || _hi_why home _HI_RC_ALL || return 1
  [[ "$out" == *"Lines for zshrc"* ]] || _hi_because "zsh's block is missing: $out" || return 1
  [[ "$out" != *bashrc* && "$out" != *bash_profile* && "$out" != *config.fish* ]] || _hi_because "a shell --shell did not name: $out"
}

# the rc file is where the user's shell reads it: zsh under $ZDOTDIR, fish
# under $XDG_CONFIG_HOME - ~/.zshrc is not written when zsh never opens it
function test_install_rc_lines_honours_zdotdir() {
  local home="$_HI_WORKDIR/zdot"
  _hi_rc_in "$home" ZDOTDIR="$home/zdot" _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines || _hi_why home _HI_RC_ALL || return 1
  grep -qF "$_HI_MARKER" "$home/zdot/.zshrc" && [ ! -e "$home/.zshrc" ] || _hi_why home _HI_MARKER
}

# ...or under the ZDOTDIR a ~/.zshenv sets, which only a zsh has in its
# environment: install runs from any shell
function test_install_rc_lines_follows_a_zshenv_zdotdir() {
  local home="$_HI_WORKDIR/zshenv"
  mkdir -p "$home"
  # shellcheck disable=SC2016 # zsh's to expand
  printf 'export ZDOTDIR="$HOME/.config/zsh"\n' >"$home/.zshenv"
  _hi_rc_in "$home" _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines || _hi_why home _HI_RC_ALL || return 1
  grep -qF "$_HI_MARKER" "$home/.config/zsh/.zshrc" && [ ! -e "$home/.zshrc" ] || _hi_why home _HI_MARKER
}

# the file is read, never sourced: the last ZDOTDIR= line counts, a path
# from ~, $HOME, or $XDG_CONFIG_HOME expands, and a value that would run or
# expand anything else reads as unset. Each row: <line>|<the rc, under $HOME>
function test_zshrc_here_reads_a_zshenv_by_grammar() {
  local home="$_HI_WORKDIR/zgrammar" line want
  mkdir -p "$home"
  _hi_prints "$home/.zshrc" _hi_rc_out "$home" -- _hi_zshrc_here || return 1
  while IFS='|' read -r line want; do
    printf 'ZDOTDIR=/first\n%s\n' "$line" >"$home/.zshenv"
    _hi_prints "$home/$want" _hi_rc_out "$home" -- _hi_zshrc_here || return 1
  done <<'ROWS'
ZDOTDIR=~/z|z/.zshrc
  export ZDOTDIR="$HOME/z" # moved|z/.zshrc
ZDOTDIR=${HOME}/z/|z/.zshrc
export ZDOTDIR='${XDG_CONFIG_HOME:-$HOME/.config}/zsh'|.config/zsh/.zshrc
ZDOTDIR=$XDG_CONFIG_HOME/zsh|.config/zsh/.zshrc
ZDOTDIR="$(dirname "$0")"|.zshrc
ZDOTDIR=/opt/$USER/zsh|.zshrc
ROWS
}

function test_install_rc_lines_honours_fish_xdg_dir() {
  local home="$_HI_WORKDIR/fishxdg"
  _hi_rc_in "$home" XDG_CONFIG_HOME="$home/xdg" _HI_RC_PRELUDE="$_HI_RC_ALL" -- install_rc_lines || _hi_why home _HI_RC_ALL || return 1
  grep -qF "$_HI_MARKER" "$home/xdg/fish/config.fish" && [ ! -e "$home/.config/fish/config.fish" ] || _hi_why home _HI_MARKER
}

# --dry-run: the block is reported, the file never touched - not even created
function test_config_shell_dry_run_writes_nothing() {
  local home="$_HI_WORKDIR/dry"
  _hi_rc_in "$home" _HI_DRY_RUN=1 -- config_shell bashrc "$home/.bashrc" 'export A=1' || _hi_why home || return 1
  [ ! -e "$home/.bashrc" ] || _hi_why home
}

# macOS: a login bash reads ~/.bash_profile, never ~/.bashrc, so the install
# teaches the one to read the other - a fresh file keeps ~/.profile in the
# chain too, one that already reads .bashrc is left alone, and ~/.bash_login
# (which wins over both) is only pointed at
function test_darwin_bash_profile_sources_bashrc() {
  local got
  local home="$_HI_WORKDIR/darwin-fresh"
  _hi_rc_in "$home" _HI_UNAME=Darwin _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  { grep -qF '. "$HOME/.bashrc"' "$home/.bash_profile" && grep -qF '. "$HOME/.profile"' "$home/.bash_profile"; } || _hi_why home _HI_MARKER || return 1
  got="$(grep -c "$_HI_MARKER" "$home/.bash_profile")"
  [ "$got" -eq 2 ] || _hi_why got home _HI_MARKER || return 1
  # ...and uninstall takes the file with it: hi created it, and an empty
  # .bash_profile would still keep a login bash from reading ~/.profile
  _hi_rc_in "$home" _HI_UNAME=Darwin -- strip_rc_lines || _hi_why home || return 1
  [ ! -e "$home/.bash_profile" ] || _hi_why home
}

# a file hi wrote into, not created, keeps existing after the strip even
# when the strip leaves it empty: the backup is the sign it was theirs
function test_strip_keeps_a_file_that_was_not_his() {
  local got
  local home="$_HI_WORKDIR/theirs"
  mkdir -p "$home"
  printf '# mine\n' >"$home/.bashrc"
  _hi_rc_in "$home" _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  _hi_rc_in "$home" -- strip_rc_lines || _hi_why home || return 1
  got="$(cat "$home/.bashrc")"
  [ -f "$home/.bashrc" ] && [ "$got" = "# mine" ] || _hi_why got home
}

# uninstall settles each .hi-orig: an rc that matches it again (a missing
# final newline is no difference) loses the backup; an rc edited since keeps
# it, with the new line named. --dry-run says both and deletes neither.
function test_strip_prunes_the_backups() {
  local home="$_HI_WORKDIR/prune" out
  mkdir -p "$home"
  printf 'echo bash-mine\n' >"$home/.bashrc"
  printf 'echo zsh-mine' >"$home/.zshrc"
  _hi_rc_in "$home" _HI_RC_PRELUDE='rc_shell_present() { [ "$1" != fish ]; }' -- install_rc_lines || _hi_why home || return 1
  printf 'echo later\n' >>"$home/.bashrc"
  out="$(_hi_rc_out "$home" _HI_DRY_RUN=1 -- strip_rc_lines)" || _hi_why home || return 1
  [[ "$out" == *"would remove $home/.zshrc.hi-orig"* ]] &&
    [[ "$out" == *"would keep $home/.bashrc.hi-orig"* ]] &&
    [ -e "$home/.zshrc.hi-orig" ] || _hi_why out home || return 1
  out="$(_hi_rc_out "$home" -- strip_rc_lines)" || _hi_why home || return 1
  [[ "$out" == *"   +echo later"* ]] &&
    [ ! -e "$home/.zshrc.hi-orig" ] && [ -e "$home/.bashrc.hi-orig" ] || _hi_why out home
}

function test_darwin_bash_profile_that_reads_bashrc_is_left_alone() {
  local home="$_HI_WORKDIR/darwin-has"
  mkdir -p "$home"
  printf 'source ~/.bashrc\n' >"$home/.bash_profile"
  _hi_rc_in "$home" _HI_UNAME=Darwin _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  _hi_prints 'source ~/.bashrc' cat "$home/.bash_profile"
}

# one that does not gets the .bashrc line under its own content - and only
# that line: the file already exists, so ~/.profile is not hi's to chain in
function test_darwin_bash_profile_without_bashrc_gets_the_line() {
  local got got2
  local home="$_HI_WORKDIR/darwin-lacks"
  mkdir -p "$home"
  printf 'export FOO=1\n' >"$home/.bash_profile"
  _hi_rc_in "$home" _HI_UNAME=Darwin _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  got="$(head -1 "$home/.bash_profile")"
  { [ "$got" = 'export FOO=1' ] && grep -qF '. "$HOME/.bashrc"' "$home/.bash_profile" && ! grep -qF '. "$HOME/.profile"' "$home/.bash_profile"; } || _hi_why got home _HI_MARKER || return 1
  got2="$(grep -c "$_HI_MARKER" "$home/.bash_profile")"
  [ "$got2" -eq 1 ] || _hi_why got2 home _HI_MARKER
}

# shfmt spreads each .bash_profile line's `{ ...; }` over five lines and
# keeps the tag on the `}` alone: an install reads them as current, and the
# strip takes all five, leaving the user's line and a file that parses
function test_darwin_bash_profile_split_by_shfmt() {
  local got
  local home="$_HI_WORKDIR/darwin-split" out
  mkdir -p "$home"
  printf '%s\n' 'export FOO=1' '[ -z "${_hi_login-}" ] && [ -r "$HOME/.bashrc" ] && {' '  _hi_login=1' \
    '  . "$HOME/.bashrc"' '  unset _hi_login' "} $_HI_MARKER" >"$home/.bash_profile"
  cp "$home/.bash_profile" "$home/split"
  out="$(_hi_rc_out "$home" _HI_UNAME=Darwin -- install_bash_profile_line)" || _hi_why out home || return 1
  [[ "$out" == *"bash_profile up to date"* ]] && cmp -s "$home/.bash_profile" "$home/split" || _hi_why out home || return 1
  _hi_rc_in "$home" _HI_UNAME=Darwin -- strip_rc_lines || _hi_why home || return 1
  got="$(cat "$home/.bash_profile")"
  [ "$got" = 'export FOO=1' ] || _hi_why got home
}

function test_darwin_bash_login_is_only_pointed_at() {
  local home="$_HI_WORKDIR/darwin-login"
  mkdir -p "$home"
  : >"$home/.bash_login"
  _hi_rc_in "$home" _HI_UNAME=Darwin _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  [ ! -e "$home/.bash_profile" ] && [ ! -s "$home/.bash_login" ] || _hi_why home
}

# hi's ~/.bash_profile lines hold $_hi_login while they source, so a
# ~/.bashrc or ~/.profile sourcing ~/.bash_profile back - common under tmux,
# whose panes are login shells - ends instead of recursing. exec'd, so a
# timeout kills the shell itself. GLOSSARY: HI.55
# shellcheck disable=SC2016 # the fixtures are the login shell's to expand
function test_bash_profile_lines_end_a_sourcing_loop() {
  local home="$_HI_WORKDIR/pingpong" got
  _hi_rc_in "$home" _HI_UNAME=Darwin -- install_bash_profile_line || _hi_why home || return 1
  printf '. "$HOME/.bash_profile"\necho profile\n' >"$home/.profile"
  printf '. "$HOME/.bash_profile"\necho rc\n' >"$home/.bashrc"
  (exec env -i HOME="$home" PATH="$PATH" bash -l -c 'echo "done:${_hi_login-unset}"' \
    </dev/null >"$home.out" 2>&1) &
  _hi_wait_pid $! 20
  got="$(tr '\n' ' ' <"$home.out")"
  [ "$_HI_WAIT_EXIT" != 124 ] && [ "$got" = "profile rc done:unset " ] ||
    _hi_because "exit $_HI_WAIT_EXIT, said: $got"$'\n'".bash_profile: $(cat "$home/.bash_profile")"
}

# --print-rc on macOS prints the .bash_profile lines for whoever manages that
# file and writes nothing - unless it sources ~/.bashrc already
function test_darwin_print_rc_prints_the_bash_profile_lines() {
  local home="$_HI_WORKDIR/darwin-print" out
  out="$(_hi_rc_out "$home" _HI_UNAME=Darwin _HI_RC_PRINT=1 -- install_bash_profile_line)" || _hi_why out || return 1
  [[ "$out" == *"Lines for bash_profile"* && "$out" == *"$_HI_MARKER"* ]] && [ ! -e "$home/.bash_profile" ] ||
    _hi_why out home || return 1
  printf '%s\n' '[ -f ~/.bashrc ] && . ~/.bashrc' >"$home/.bash_profile"
  out="$(_hi_rc_out "$home" _HI_UNAME=Darwin _HI_RC_PRINT=1 -- install_bash_profile_line)" || _hi_why out || return 1
  [[ "$out" != *"Lines for bash_profile"* ]] || _hi_why out
}

# ...and nowhere else: Linux gets no .bash_profile
function test_linux_gets_no_bash_profile() {
  local home="$_HI_WORKDIR/linux"
  _hi_rc_in "$home" _HI_UNAME=Linux _HI_RC_PRELUDE='rc_shell_present() { [ "$1" = bash ]; }' -- install_rc_lines || _hi_why home || return 1
  [ ! -e "$home/.bash_profile" ] || _hi_why home
}

# check_shell_configs walks the whole roster and names the one that is
# broken, in that file's own dialect: a fish config that bash would not even
# read is checked by fish
function test_check_shell_configs_names_the_broken_roster_file() {
  local home="$_HI_WORKDIR/roster-broken" out
  mkdir -p "$home/.config/fish"
  printf 'echo fine\n' >"$home/.bashrc"
  printf 'echo fine\n' >"$home/.zshrc"
  printf 'if true\n' >"$home/.config/fish/config.fish"
  ! out="$(_hi_rc_out "$home" -- check_shell_configs)" || _hi_why out home || return 1
  [[ "$out" == *"config.fish) has issues"* && "$out" != *".bashrc) has issues"* && "$out" != *".zshrc) has issues"* ]] || _hi_why out
}

# _hi_rc_out - _hi_rc_in with the transcript kept, for the cases that assert
# on what was said rather than on the files
function _hi_rc_out() { _hi_rc_probe output "$@"; }

# config_validate_shells at a terminal: the one question install.sh asks.
# A y goes on; an n aborts, in words.
function test_config_validate_shells_asks_at_a_terminal() {
  local home="$_HI_WORKDIR/gate-tty" reply
  mkdir -p "$home"
  printf 'if [ 1 = 1 ]; then\n' >"$home/.bashrc"
  for reply in y n; do
    printf '%s\n' "$reply" |
      env HOME="$home" "${_HI_PTY_FORCED[@]}" bash -c "$_HI_RC_SOURCES"'
        config_validate_shells && echo GATE_WENT_ON' >"$_HI_WORKDIR/gate-tty.$reply.out" 2>&1 &
    _hi_wait_pid "$!" "${_HI_CASE_TIMEOUT:-60}"
    [ "$_HI_WAIT_EXIT" != 124 ] || _hi_why _HI_WAIT_EXIT || return 1
  done
  { grep -q "Continue installing anyway" "$_HI_WORKDIR/gate-tty.y.out" &&
    grep -q GATE_WENT_ON "$_HI_WORKDIR/gate-tty.y.out" &&
    grep -q "aborting install" "$_HI_WORKDIR/gate-tty.n.out" &&
    ! grep -q GATE_WENT_ON "$_HI_WORKDIR/gate-tty.n.out"; } || _hi_why
}

function test_check_one_config_verdicts() {
  local home="$_HI_WORKDIR/checkone"
  mkdir -p "$home"
  printf 'echo fine\n' >"$home/good.sh"
  printf 'if true; then\n' >"$home/bad.sh"
  : >"$home/empty.sh"
  _hi_rc_in "$home" -- check_one_config bash "$home/good.sh" bash -n || _hi_why home || return 1
  ! _hi_rc_in "$home" -- check_one_config bash "$home/bad.sh" bash -n || _hi_why home || return 1
  # a missing or empty file and a missing checker are silent skips, not failures
  _hi_rc_in "$home" -- check_one_config bash "$home/absent.sh" bash -n || _hi_why home || return 1
  _hi_rc_in "$home" -- check_one_config bash "$home/empty.sh" bash -n || _hi_why home || return 1
  _hi_rc_in "$home" -- check_one_config x "$home/good.sh" no-such-tool-9x -n || _hi_why home
}

# On the message and not on the bare exit status, the way the roster case
# above already asserts: a row `_hi_config_check` *skipped* - the file missing
# or unreadable when the child opened it, rc 2 - returns 0 exactly as a clean
# parse does, and `! _hi_rc_in` cannot tell those apart. A Windows runner
# reported this case red with an empty transcript, which is the failure that
# distinction hides; whatever the child saw is now in the log.
function test_check_shell_configs_flags_a_broken_rc() {
  local home="$_HI_WORKDIR/checkall" out
  mkdir -p "$home"
  printf 'echo fine\n' >"$home/.bashrc"
  out="$(_hi_rc_out "$home" -- check_shell_configs)" || _hi_because "a valid .bashrc was flagged: $out" || return 1
  printf 'if true; then\n' >"$home/.bashrc"
  ! out="$(_hi_rc_out "$home" -- check_shell_configs)" ||
    _hi_because "a broken .bashrc was waved through; the child saw: $out" || return 1
  [[ "$out" == *".bashrc) has issues"* ]] || _hi_because "flagged, but not as .bashrc: $out"
}

# --yes waves a broken config through; a non-interactive run without it aborts
# (install.sh rewrites the very files that failed to parse)
function test_config_validate_shells_gate() {
  local home="$_HI_WORKDIR/gate"
  mkdir -p "$home"
  printf 'if true; then\n' >"$home/.bashrc"
  _hi_rc_in "$home" _HI_ASSUME_YES=1 -- config_validate_shells || _hi_why home || return 1
  ! _hi_rc_in "$home" _HI_ASSUME_YES=0 -- config_validate_shells </dev/null 2>/dev/null || _hi_why home
}

# link_owner asks whichever package manager is on PATH, first answer wins.
# Each manager is a stub that prints its real tool's shape for an owned path
# and fails for a foreign one; the child's PATH is the stub directory alone
# (set after the sources - `env PATH=` would stop env finding bash), so the
# verdicts are about the parsing, not about what this box has installed.
function _hi_link_owner_with() {
  local mgrdir="$1" path="$2"
  bash -c "$_HI_RC_SOURCES"'
    PATH="$1"
    link_owner "$2"' link_owner_probe "$mgrdir" "$path"
}

function test_link_owner_per_package_manager() {
  local home="$_HI_WORKDIR/linkowner" mgr name answer want got
  mkdir -p "$home/none.bin"
  for mgr in 'pacman|say-hi|say-hi' 'dpkg|say-hi: /usr/bin/hi|say-hi' \
    'rpm|say-hi-0.1.0-1.x86_64|say-hi-0.1.0-1.x86_64' \
    'apk|/usr/bin/hi is owned by say-hi-0.1.0-r0|say-hi-0.1.0-r0'; do
    name="${mgr%%|*}"
    answer="${mgr#*|}"
    want="${answer#*|}"
    answer="${answer%%|*}"
    _hi_script "$home/$name.bin/$name" '#!/bin/sh' 'case "$*" in' "*/usr/bin/hi*) echo '$answer' ;;" '*) exit 1 ;;' 'esac'
    got="$(_hi_link_owner_with "$home/$name.bin" /usr/bin/hi)" || _hi_because "$name: link_owner failed on an owned path" || return 1
    [ "$got" = "$want" ] || _hi_because "$name: got [$got] want [$want]" || return 1
    # the same manager, a path nothing owns: no answer, not an empty one
    ! _hi_link_owner_with "$home/$name.bin" /usr/bin/other >/dev/null || _hi_because "$name: claimed a path it does not own" || return 1
  done
  # no manager at all: failure, not a crash
  ! _hi_link_owner_with "$home/none.bin" /usr/bin/hi >/dev/null || _hi_why home
}

function run_rc_lines_test() {
  _hi_h1 "Testing scripts/rc.sh (the lines hi owns in a user's rc files)"
  _hi_workdir rc_lines
  _hi_suite_begin

  _hi_h2 "Testing: config_shell"
  _hi_check "Fresh write tags every line" test_config_shell_fresh_write
  _hi_check "Second run changes nothing" test_config_shell_is_idempotent
  _hi_check "Stale lines are repaired, not appended" test_config_shell_repairs_stale_lines
  _hi_check "Foreign lines survive" test_config_shell_preserves_foreign_lines
  _hi_check "One-time backup stays the pre-hi original" test_config_shell_one_time_backup
  _hi_check "No backup of an empty file" test_config_shell_no_backup_of_an_empty_file
  _hi_check "Appends at the end" test_config_shell_appends_at_the_end
  _hi_check "Keeps the file's mode" test_config_shell_preserves_the_mode
  _hi_check "Keeps a hardlink joined" test_config_shell_preserves_hardlinks
  _hi_check "A refused rewrite is said, the file left as it was" test_config_shell_reports_a_refused_rewrite
  _hi_check "A realigned comment column is no change" test_config_shell_takes_a_realigned_block_as_current
  _hi_check_requires shfmt "An rc and settings.sh through shfmt stay current" test_a_shfmt_run_leaves_the_lines_current

  _hi_h2 "Testing: strip_marker"
  _hi_check "Removes only hi's lines" test_strip_marker_removes_only_hi_lines
  _hi_check "A missing file is fine" test_strip_marker_missing_file_is_fine
  _hi_check "tmpdir_line: each dialect's _HI_HOME line" test_tmpdir_line_dialects
  _hi_check "...a tree called anything else is named by its root" test_tmpdir_line_names_an_odd_tree_by_its_root

  _hi_h2 "Testing: install_rc_lines / strip_rc_lines"
  _hi_check "Install covers the local roster, per dialect" test_install_rc_lines_covers_the_roster
  _hi_check "A non-interactive bash runs the rest of .bashrc, hi skipped" test_install_bash_line_leaves_the_rest_of_bashrc
  _hi_check "Strip restores the originals byte for byte" test_strip_rc_lines_restores_the_originals
  _hi_check "A shell that is not installed gets no rc file" test_install_rc_lines_skips_an_absent_shell
  _hi_check "No --shell: the login shell and shells with an rc" test_install_rc_lines_wires_the_shells_in_use
  _hi_check "--shell names them instead" test_install_rc_lines_takes_a_shell_list
  _hi_check "A login shell hi does not wire gets them all" test_install_rc_lines_falls_back_to_every_shell
  _hi_check "A missing tree costs a shell nothing" test_rc_lines_survive_a_missing_tree
  _hi_check "The portable block spells \$HOME" test_rc_lines_portable_spells_home
  _hi_check "...is the same from a clone and a package" test_rc_lines_portable_is_one_block_for_every_install
  _hi_check "...fish's looks in the same places" test_rc_lines_portable_fish_looks_in_the_same_places
  _hi_check "...and its older form still reads as wired" test_rc_block_form_knows_the_older_portable_block
  _hi_check "...the one from before it looked for Homebrew too" test_rc_block_form_knows_the_block_from_before_homebrew
  _hi_check "...and fish's from before its floor moved" test_rc_block_form_knows_the_fish_block_from_before_the_floor_moved
  _hi_check "...and the one shfmt split, which an install takes whole" test_rc_block_form_knows_a_split_probe
  _hi_check_capable symlink "A Homebrew keg is named through its opt link" test_rc_home_names_a_keg_through_opt
  _hi_check "--print-rc writes nothing, and its block is kept" test_print_rc_writes_nothing_and_its_block_is_kept
  _hi_check "...and prints only the shells --shell names" test_print_rc_prints_only_the_shells_named
  _hi_check "zsh's rc lives under \$ZDOTDIR" test_install_rc_lines_honours_zdotdir
  _hi_check "...the one a ~/.zshenv sets too" test_install_rc_lines_follows_a_zshenv_zdotdir
  _hi_check "...read by a grammar, never sourced" test_zshrc_here_reads_a_zshenv_by_grammar
  _hi_check "fish's rc lives under \$XDG_CONFIG_HOME" test_install_rc_lines_honours_fish_xdg_dir
  _hi_check "--dry-run writes nothing" test_config_shell_dry_run_writes_nothing
  _hi_check "macOS: .bash_profile learns to read .bashrc, and forgets on strip" test_darwin_bash_profile_sources_bashrc
  _hi_check "macOS: a .bash_profile that already does is left alone" test_darwin_bash_profile_that_reads_bashrc_is_left_alone
  _hi_check "macOS: one that does not gets the line appended" test_darwin_bash_profile_without_bashrc_gets_the_line
  _hi_check "macOS: .bash_login is pointed at, not edited" test_darwin_bash_login_is_only_pointed_at
  _hi_check "macOS: .bash_profile lines shfmt split stay current, and strip whole" test_darwin_bash_profile_split_by_shfmt
  _hi_check "Linux gets no .bash_profile" test_linux_gets_no_bash_profile
  _hi_check "The .bash_profile lines end a sourcing loop" test_bash_profile_lines_end_a_sourcing_loop
  _hi_check "--print-rc on macOS prints the .bash_profile lines" test_darwin_print_rc_prints_the_bash_profile_lines
  _hi_check "A file that was theirs survives an emptying strip" test_strip_keeps_a_file_that_was_not_his
  _hi_check "Strip removes a backup it matches, keeps and names one it does not" test_strip_prunes_the_backups

  _hi_h2 "Testing: the syntax gate"
  _hi_check "check_one_config's verdicts" test_check_one_config_verdicts
  _hi_check "check_shell_configs flags a broken rc" test_check_shell_configs_flags_a_broken_rc
  _hi_check_requires fish "check_shell_configs names the broken roster file" test_check_shell_configs_names_the_broken_roster_file
  _hi_check_capable pty "config_validate_shells asks at a terminal" test_config_validate_shells_asks_at_a_terminal
  _hi_check "config_validate_shells: --yes vs non-interactive" test_config_validate_shells_gate

  _hi_h2 "Testing: link_owner"
  _hi_check "One verdict per package manager, none without one" test_link_owner_per_package_manager

  _hi_suite_end "rc.sh"
}

run_rc_lines_test
