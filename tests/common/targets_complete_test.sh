#!/usr/bin/env bash
# Completion over common/targets.sh: bash's _hi_complete, the flag roster, and
# the package and color words.
# A part of targets_test.sh, a suite of its own so the Windows shards split them.
# The preamble's source line is targets_test.sh's - it sources the harness, and
# holds the helpers the parts share (GLOSSARY: HI.34).
#
# GLOSSARY: HI.30 + HI.34
# shellcheck disable=SC2329
set -euo pipefail

_HI_TARGETS_PART=complete
# shellcheck source=./targets_test.sh
source "${BASH_SOURCE[0]%/*}/targets_test.sh"

# common/bash.sh's completion function, the other half of this file's subject:
# the cases above prove targets.sh produces the right rows, these prove
# _hi_complete turns them into the right COMPREPLY. It reads $_HI_TARGETS,
# $COMP_WORDS, and $COMP_CWORD, so all three are set here and the shimmed PATH
# gives it the same fixed backend list every other case sees.
# A child bash rather than a source into this one: common/bash.sh is an
# interactive rc, and sourcing it here would drop its aliases (rm -iv, cp -rv)
# and readline binds on every case that runs after. The three toggles switch
# off everything except the completion itself, which sits outside all of them.
#
# _hi_completions_for <word...> - COMPREPLY for `hi <word...>`, the last word the
# one under the cursor, after $_HI_TEST_TABS (1) TABs in one shell.
function _hi_completions_for() {
  PATH="$_HI_SHIM_PATH" _HI_SSH_CONFIG="$_HI_CONFIG" \
    _HI_DISABLE_PROMPT=1 \
    bash -c '
      # shellcheck source=../../common/bash.sh
      source "$_HI_BASHRC"
      COMP_WORDS=(hi "$@")
      COMP_CWORD=$#
      n=${_HI_TEST_TABS:-1}
      while [ "$n" -gt 0 ]; do COMPREPLY=(); _hi_complete; n=$((n - 1)); done
      printf "%s\n" ${COMPREPLY[@]+"${COMPREPLY[@]}"}
    ' _ "$@"
}

function test_complete_offers_every_target() {
  local out
  out="$(_hi_completions_for "")"
  { printf '%s\n' "$out" | grep -x alpha >/dev/null &&
    printf '%s\n' "$out" | grep -x pod-one >/dev/null &&
    printf '%s\n' "$out" | grep -x abc12345 >/dev/null; } || _hi_why out
}

function test_complete_filters_by_the_typed_prefix() {
  local out
  out="$(_hi_completions_for pod-)"
  printf '%s\n' "$out" | grep -x pod-one >/dev/null || _hi_why out || return 1
  ! printf '%s\n' "$out" | grep -x alpha >/dev/null || _hi_why out
}

# targets.sh emits "<name>\t<kind>"; only the name is a completion, or every
# suggestion would arrive with a literal tab and its backend glued on
function test_complete_drops_the_kind_column() {
  ! _hi_completions_for "" | grep $'\t' >/dev/null || _hi_why
}

function test_complete_is_empty_for_an_unmatched_prefix() {
  _hi_prints "" _hi_completions_for zzz-no-such-target
}

# The in-shell TTL cache: targets.sh's own file cache already makes a repeat
# TAB cheap, and this makes it free. What is counted is the *fork* - `sh
# $_HI_TARGETS` - because that is the thing being avoided, and counting it
# from outside is the only honest way to see it. paths.sh re-exports
# $_HI_TARGETS over anything the environment says, so the counter is a shim
# `sh` on $PATH rather than a fake script path; it only counts the runs that
# are the target list, and execs the real sh either way.
#
# _hi_complete_forks <ttl> - how many times two back-to-back completions in
# one shell actually run the target list.
function _hi_complete_forks() {
  local dir="$_HI_WORKDIR/shcount" counter="$_HI_WORKDIR/sh.calls"
  : >"$counter"
  # shellcheck disable=SC2016 # the shim's own $1 and $@
  _hi_script "$dir/sh" '#!/bin/sh' 'case "$1" in' "*targets.sh) echo ran >>\"$counter\" ;;" 'esac' "exec $(command -v sh) \"\$@\""
  _HI_SHIM_PATH="$dir:$_HI_SHIM_PATH" _HI_TARGETS_TTL="$1" _HI_TEST_TABS=2 _hi_completions_for "" >/dev/null 2>&1
  grep -c . "$counter" || true
}

# the cached path must still produce completions, not just skip the fork
function test_complete_still_answers_from_the_cache() {
  local out
  out="$(_HI_TEST_TABS=2 _hi_completions_for "")"
  printf '%s\n' "$out" | grep -x alpha >/dev/null || _hi_why out
}

# The drift check the roster exists for. hi.sh's --help heredoc and docs/hi.1
# both spell these out; targets.sh is a third copy, and the only one a
# completion reads - so a flag that stops agreeing with --help is a flag the
# user is offered and hi then rejects.
function test_flags_all_appear_in_help() {
  local flag help bad=0
  help="$(_HI_HOME="$_HI_HOME" bash "$_HI_ROOT/hi.sh" --help 2>&1)" || true
  while IFS=$'\t' read -r flag _; do
    case "$help" in
    *"$flag"*) ;;
    *)
      _hi_cecho "   targets.sh offers $flag, which hi --help does not list" "$RED"
      bad=1
      ;;
    esac
  done < <(sh "$_HI_ROOT/common/targets.sh" flags)
  [ "$bad" = 0 ] || _hi_why bad
}

# ...and the other direction, which is the one that rots quietly: a flag added
# to hi.sh that nobody can TAB to.
function test_help_flags_all_appear_in_roster() {
  local flag roster bad=0
  roster="$(sh "$_HI_ROOT/common/targets.sh" flags | cut -f1)"
  # the long options out of the two --help blocks, which is every flag hi parses
  # except -h (its --help twin is listed, and a single letter is not worth
  # completing)
  while read -r flag; do
    case $'\n'"$roster"$'\n' in
    *$'\n'"$flag"$'\n'*) ;;
    *)
      _hi_cecho "   hi --help lists $flag, which targets.sh does not offer" "$RED"
      bad=1
      ;;
    esac
  done < <(_HI_HOME="$_HI_HOME" bash "$_HI_ROOT/hi.sh" --help 2>&1 |
    sed -n 's/^ *\(--[a-z-]\{2,\}\).*/\1/p' | sort -u)
  [ "$bad" = 0 ] || _hi_why bad
}

# Every row carries its help clause after a tab - what fish shows beside the
# flag and zsh beside the match - and it is common/flags' own clause, not a
# copy. Pinned on two rows with different <needs> so the gate above keeps the
# column intact.
function test_flags_carry_their_help_as_a_second_column() {
  local out flag help table
  out="$(sh "$_HI_ROOT/common/targets.sh" flags)"
  while IFS=$'\t' read -r flag help; do
    [ -n "$help" ] || _hi_because "$flag has no help column" || return 1
    table="$(sed -n "s/^$flag|[^|]*|[^|]*|[^|]*|[^|]*|//p" "$_HI_ROOT/common/flags")"
    [ "$help" = "$table" ] || _hi_because "$flag: roster says '$help', common/flags says '$table'" || return 1
  done <<<"$out"
  case "$out" in *'--plain'$'\t'*) ;; *) _hi_why out || return 1 ;; esac
  case "$out" in *'--doctor'$'\t'*) ;; *) _hi_why out || return 1 ;; esac
}

# $0 with no slash - `sh targets.sh` run from inside common/ - still finds
# the tree at `..`: the table is read, and --doctor's scripts/ is found there
function test_flags_answer_when_run_from_common() {
  local out
  out="$(cd "$_HI_ROOT/common" && sh targets.sh flags)"
  case "$out" in *'--plain'$'\t'*) ;; *) _hi_why out || return 1 ;; esac
  case "$out" in *'--doctor'$'\t'*) ;; *) _hi_why out || return 1 ;; esac
}

# Inside a session the local sub-commands need a checkout the payload does not
# carry, so completing one lands on hi.sh's refusal. The roster has to know.
# --doctor is one of them, despite looking portable as a read-only probe:
# scripts/doctor.sh is not in $_HI_PAYLOAD, so `hi --doctor` on a target
# answers $_HI_NO_CHECKOUT like the rest.
function test_flags_drop_local_subcommands_in_a_session() {
  local out flag
  out="$(_HI_REMOTE_SESSION=1 sh "$_HI_ROOT/common/targets.sh" flags | cut -f1)"
  for flag in --install --doctor --preview --update; do
    case $'\n'"$out"$'\n' in
    *$'\n'"$flag"$'\n'*)
      _hi_because "a session was offered $flag" || return 1
      ;;
    esac
  done
  # ...while the connect flags, which do work there, are still offered
  case $'\n'"$out"$'\n' in
  *$'\n--use\n'*) return 0 ;;
  esac
  _hi_because "a session lost --use, which works there"
}

# The case _HI_REMOTE_SESSION cannot see. A package-manager install ships
# scripts/ - so every sub-command above works - but not .git, so --update is
# the one that must not be offered there. The
# roster is answered out of a staged tree rather than this checkout, because
# this checkout has all three and would pass either way.
function test_flags_drop_what_a_package_lacks() {
  local tree="$_HI_WORKDIR/pkgtree" out flag
  mkdir -p "$tree/common" "$tree/scripts"
  cp "$_HI_ROOT/common/targets.sh" "$_HI_ROOT/common/flags" "$tree/common/"
  out="$(sh "$tree/common/targets.sh" flags | cut -f1)"
  case $'\n'"$out"$'\n' in
  *$'\n--update\n'*)
    _hi_because "a packaged install was offered --update" || return 1
    ;;
  esac
  case $'\n'"$out"$'\n' in
  *$'\n--doctor\n'*) return 0 ;;
  esac
  _hi_because "a packaged install lost --doctor, which works there"
}

# The roster's four cases above pin targets.sh; these two pin the half that
# reaches it. _hi_complete branches on the typed word, and a branch nothing
# drives is a branch that can be deleted by accident - the completion would
# still "work" for targets and quietly offer none of hi's own options.
function test_complete_offers_hi_flags_for_a_dash_word() {
  local out
  out="$(_hi_completions_for --)"
  { printf '%s\n' "$out" | grep -x -- --doctor >/dev/null &&
    printf '%s\n' "$out" | grep -x -- --preview >/dev/null; } || _hi_why out
}

# behind a local command the roster is that command's own switches, read off
# common/flags' argument column; behind anything else it is hi's own, as before
function test_flags_behind_a_local_command_are_its_switches() {
  local out got got2 got3
  out="$(sh "$_HI_TARGETS" flags --install | cut -f1 | tr '\n' ' ')"
  [ "$out" = "--yes --link --shell --print-rc --preset --dry-run " ] || _hi_because "flags --install gave: $out" || return 1
  got="$(sh "$_HI_TARGETS" flags --doctor | cut -f1 | tr '\n' ' ')"
  [ "$got" = "--json --problems --text --use " ] || _hi_why got _HI_TARGETS || return 1
  # a row with no switches offers nothing; a connect flag or a target first
  # is not a local command, so the top-level roster stands
  ! sh "$_HI_TARGETS" flags --update | grep -v -- --dry-run >/dev/null || _hi_why _HI_TARGETS || return 1
  # --preview acts locally too, with --text its one switch: that, not hi's roster
  got="$(sh "$_HI_TARGETS" flags --preview | cut -f1 | tr '\n' ' ')"
  [ "$got" = "--text " ] || _hi_why got _HI_TARGETS || return 1
  got="$(sh "$_HI_TARGETS" flags --plain)"
  got2="$(sh "$_HI_TARGETS" flags)"
  got3="$(sh "$_HI_TARGETS" flags somehost)"
  [ "$got" = "$got2" ] && [ "$got3" = "$got2" ] || _hi_why got got2 got3 _HI_TARGETS
}

function test_complete_offers_a_local_commands_switches() {
  local out
  out="$(_hi_completions_for --install --)"
  { printf '%s\n' "$out" | grep -x -- --dry-run >/dev/null &&
    printf '%s\n' "$out" | grep -x -- --link >/dev/null &&
    ! printf '%s\n' "$out" | grep -x -- --doctor >/dev/null; } || _hi_why out
}

# the word after --preview or --use is that flag's own roster, prefix-filtered
# here, and never a target: alpha (the shim docker's container) must not show
function test_complete_the_word_after_preview_and_use() {
  local out
  out="$(_hi_completions_for --preview "")"
  printf '%s\n' "$out" | grep -x header >/dev/null || _hi_why out || return 1
  printf '%s\n' "$out" | grep -x colors >/dev/null || _hi_why out || return 1
  if printf '%s\n' "$out" | grep -x alpha >/dev/null; then
    _hi_because "--preview's word reached the target list" || return 1
  fi
  out="$(_hi_completions_for --use "do")"
  [ "$out" = docker ] || _hi_because "--use do: $out" || return 1
  # ...and once the word is taken, the next one is a target again
  out="$(_hi_completions_for docker "")"
  printf '%s\n' "$out" | grep -x alpha >/dev/null || _hi_why out
}

# --link and --preset complete their values; --update the checkout's release
# tags, exactly git's own list (empty on a shallow, tagless CI checkout)
function test_complete_the_word_after_link_preset_and_update() {
  local out got got2
  out="$(_hi_completions_for --link "" | sort | tr '\n' ' ')"
  [ "$out" = "none system user " ] || _hi_because "--link: $out" || return 1
  out="$(_hi_completions_for --preset "" | sort | tr '\n' ' ')"
  [ "$out" = "balanced everything lean minimal " ] || _hi_because "--preset: $out" || return 1
  got="$(_hi_completions_for --update "")"
  got2="$(git -C "$_HI_ROOT" tag --list 'v*' --sort=-v:refname 2>/dev/null)"
  [ "$got" = "$got2" ] || _hi_why got got2
}

# --shell completes the names install.sh's own check takes, the list spelled
# in both files
function test_shell_words_match_what_install_takes() {
  local want got
  want="$(sed -n 's/^      \(bash | zsh | fish | all\)) ;;$/\1/p' "$_HI_ROOT/scripts/install.sh" | tr -d '|' | tr -s ' ' '\n' | sort | tr '\n' ' ')"
  got="$(_hi_completions_for --shell "" | sort | tr '\n' ' ')"
  [ -n "$want" ] && [ "$got" = "$want" ] || _hi_because "install.sh takes [$want], targets.sh offers [$got]" || return 1
  _hi_prints zsh _hi_completions_for --shell z
}

# the preset names targets.sh offers are configure.sh's table, spelled twice
function test_preset_words_match_the_presets_table() {
  local want got
  want="$(sed -n '/^_HI_PRESETS=(/,/^)/p' "$_HI_ROOT/scripts/configure.sh" |
    sed -n 's/^  "\([a-z]*\)|.*/\1/p' | sort | tr '\n' ' ')"
  got="$(sh "$_HI_TARGETS" words --preset | cut -f1 | sort | tr '\n' ' ')"
  [ "$got" = "$want" ] || _hi_because "configure.sh's presets are [$want], targets.sh offers [$got]"
}

# ...and the prefix filter is the completion's own, not targets.sh's: the
# roster is emitted whole and matched here. The target assertion is the one
# that matters - $_HI_SHIM_PATH has a docker answering `alpha`, so a dash word
# that fell through to the target branch would show it.
function test_complete_flags_filter_by_prefix_and_never_reach_targets() {
  local out
  out="$(_hi_completions_for --pl)"
  printf '%s\n' "$out" | grep -x -- --plain >/dev/null || _hi_why out || return 1
  if printf '%s\n' "$out" | grep -x -- --preview >/dev/null; then
    _hi_because "--pl also offered --preview" || return 1
  fi
  if printf '%s\n' "$out" | grep -x alpha >/dev/null; then
    _hi_because "a dash word reached the target list" || return 1
  fi
  return 0
}

# `hi --<TAB>` must not wait on a docker daemon or an ssh config. Pinned by
# pointing every backend at a command that would hang if it were ever run.
function test_flags_do_not_probe() {
  local out
  out="$(
    PATH="/nonexistent-hi-test-path:$PATH" \
      _HI_PROBE_TIMEOUT=0 sh "$_HI_ROOT/common/targets.sh" flags | cut -f1
  )"
  case $'\n'"$out"$'\n' in
  *$'\n--doctor\n'*) return 0 ;;
  esac
  _hi_because "flags did not answer with an empty PATH - something probed"
}

# paths.sh's $_HI_WORD_FLAGS is the membership test all four completions use;
# targets.sh's `words` case is the content. Nothing made the two agree, so a
# new word-taking flag could land here and silently never complete anywhere.
# ...and common/flags' <argument> column is where a word-taking flag is
# declared: a single <word> there is exactly what $_HI_WORD_FLAGS must list
# (paths.sh cannot derive it - its dialect is plain exports, fish included)
function test_word_flags_match_the_flags_table() {
  local want got
  # a flag whose argument column opens with a word (--use <backend>,
  # --update [<tag>]), plus every switch inside any column that takes one
  # (--preset <name>, --link {none,user,system})
  want="$( (
    sed -n 's/^\(--[a-z-]*\)|\[\{0,1\}<.*/\1/p' "$_HI_ROOT/common/flags"
    grep -oE -- '--[a-z-]+ [<{]' "$_HI_ROOT/common/flags" | cut -d' ' -f1
  ) | sort -u | tr '\n' ' ')"
  # shellcheck disable=SC2086 # the split is the roster
  got="$(printf '%s\n' $_HI_WORD_FLAGS | sort | tr '\n' ' ')"
  [ "$got" = "$want" ] || _hi_because "common/flags takes a word for [$want], _HI_WORD_FLAGS names [$got]"
}

# the --preview subjects are spelled four times - preview.sh's usage line,
# targets.sh's words roster, common/flags' help clause, and hi.1's synopsis -
# so the other three are pinned to preview.sh's, the list its dispatch checks
function test_preview_subjects_agree_everywhere() {
  local want got subj bad=""
  want="$(sed -n 's/^Usage: .*<\([a-z|]*\)>$/\1/p' "$_HI_ROOT/scripts/preview.sh" | tr '|' '\n' | sort | tr '\n' ' ')"
  got="$(sh "$_HI_TARGETS" words --preview | cut -f1 | sort | tr '\n' ' ')"
  [ -n "$want" ] && [ "$got" = "$want" ] || _hi_because "targets.sh offers [$got], preview.sh's usage names [$want]" || return 1
  for subj in $want; do
    grep -q -- "^--preview|.*$subj" "$_HI_ROOT/common/flags" || bad="$bad common/flags:$subj"
    grep -A1 -F '.B hi \-\-preview' "$_HI_ROOT/docs/hi.1" | grep "$subj" >/dev/null || bad="$bad hi.1:$subj"
  done
  [ -z "$bad" ] || _hi_because "--preview subjects missing:$bad"
}

function test_word_flags_match_the_words_roster() {
  local arms want got
  # the arm labels of the `words` case, one per line; `--a | --b)` gives both.
  # shellcheck disable=SC2016 # the sed script is literal, not an expansion
  # ...and the flags common/flags gives <flag>=<word> rows
  arms="$({
    sed -n '/if \[ "\$kind" = words \]/,/^fi$/p' "$_HI_TARGETS" |
      sed -n 's/^  \(--[a-z| -]*\))$/\1/p' | tr -d ' ' | tr '|' '\n'
    sed -n 's/^\(--[a-z-]*\)=.*/\1/p' "$_HI_ROOT/common/flags"
  } | sort -u | tr '\n' ' ')"
  # shellcheck disable=SC2086 # the split is the roster
  want="$(printf '%s\n' $_HI_WORD_FLAGS | sort | tr '\n' ' ')"
  got="$arms"
  [ "$got" = "$want" ] || _hi_because "targets.sh answers for [$got], _HI_WORD_FLAGS names [$want]"
}

# --disable-plugin: every plugin of the tree's plugins file, read as text, then
# the overlay's; a group, a file's own table, a member, and hi's own files
# (colors, settings.sh) are no words
function test_words_plugin_off_lists_the_plugins() {
  local out cfg="$_HI_WORKDIR/words-plugins"
  mkdir -p "$cfg"
  printf '# mine\n[mine.task]\n  wire   =   "env:TASKRC"\nfiles = "taskrc"\n  [ mine . b ] # mine too\nfiles = "b.rc b.d/"\nbad line\n[mine.b."b.d/"]\nwire = "-"\n' >"$cfg/plugins"
  out=" $(_HI_CONFIG_DIR="$cfg" sh "$_HI_TARGETS" words --disable-plugin | cut -f1 | tr '\n' ' ')"
  [[ "$out" == *" vim "* && "$out" == *" hx "* && "$out" == *" readline "* ]] &&
    [[ "$out" == *" micro "* && "$out" == *" extensions "* && "$out" == *" task "* && "$out" == *" b "* ]] &&
    [[ "$out" != *" editors "* && "$out" != *" mine "* && "$out" != *" colors "* && "$out" != *" settings.sh "* && "$out" != *" bad "* && "$out" != *" taskrc "* && "$out" != *"b.d"* ]] ||
    _hi_because "offered: $out"
}

# ...which is the list scripts/plugins.sh takes: every word hi.sh's own
# reading of the table gives is one targets.sh's text reading offers
function test_words_plugin_off_match_the_table() {
  local out want w
  out=" $(_HI_CONFIG_DIR="$_HI_WORKDIR/no-such-overlay" sh "$_HI_TARGETS" words --disable-plugin | cut -f1 | tr '\n' ' ')"
  want="$(_HI_CONFIG_DIR="$_HI_WORKDIR/no-such-overlay" bash -c '
    set -- && source "$_HI_LAUNCHER" && source "$_HI_ROOT/scripts/lib.sh" && _hi_plugin_rows' | cut -d"|" -f1 | sort -u)"
  [ -n "$want" ] || _hi_why want || return 1
  for w in $want; do
    case "$out" in *" $w "*) ;; *) _hi_because "targets.sh does not offer $w: $out" || return 1 ;; esac
  done
}

# --enable-plugin: the words that are off, as settings.sh's last list has them;
# --edit: hi's own four files, there or not, then every other file of the
# overlay, by its path under it
function test_words_plugin_on_and_edit_read_the_overlay() {
  local got got2
  local out cfg="$_HI_WORKDIR/words-plugins-on"
  mkdir -p "$cfg/vim"
  printf '#!/bin/sh\nexport _HI_PLUGINS_OFF=old\nexport _HI_PLUGINS_OFF="bat, vim"\n' >"$cfg/settings.sh"
  printf '[mine.task]\nfiles = "taskrc"\n' >"$cfg/plugins"
  printf 'set number\n' >"$cfg/vim/vimrc"
  out="$(_HI_CONFIG_DIR="$cfg" sh "$_HI_TARGETS" words --enable-plugin | cut -f1 | tr '\n' ' ')"
  [ "$out" = "bat vim " ] || _hi_because "--enable-plugin offered: $out" || return 1
  out="$(_HI_CONFIG_DIR="$cfg" sh "$_HI_TARGETS" words --edit | cut -f1 | tr '\n' ' ')"
  [ "$out" = "settings.sh colors packages plugins vim/vimrc " ] || _hi_because "--edit offered: $out" || return 1
  got="$(_HI_CONFIG_DIR="$_HI_WORKDIR/no-such-overlay" sh "$_HI_TARGETS" words --edit | cut -f1 | tr '\n' ' ')"
  got2="$(_HI_CONFIG_DIR="$_HI_WORKDIR/no-such-overlay" sh "$_HI_TARGETS" words --enable-plugin)"
  [ "$got" = "settings.sh colors packages plugins " ] && [ -z "$got2" ] || _hi_why got got2 cfg _HI_TARGETS
}

function run_targets_complete_tests() {
  _hi_targets_begin

  _hi_h1 "Testing common/targets.sh (completion)"

  _hi_h2 "Testing: common/bash.sh's _hi_complete"
  _hi_check "Offers every target" test_complete_offers_every_target
  _hi_check "Filters by the typed prefix" test_complete_filters_by_the_typed_prefix
  _hi_check "Drops the kind column" test_complete_drops_the_kind_column
  _hi_check "Empty for an unmatched prefix" test_complete_is_empty_for_an_unmatched_prefix
  _hi_check_eq "A repeat TAB inside the TTL forks nothing" 1 _hi_complete_forks 5
  # ...and TTL 0 means no cache at all - the same thing it means to targets.sh
  _hi_check_eq "TTL 0 refetches every time" 2 _hi_complete_forks 0
  _hi_check "The cached answer is still an answer" test_complete_still_answers_from_the_cache

  _hi_h2 "Testing: the flag roster"
  _hi_check "flags: every one is in hi --help" test_flags_all_appear_in_help
  _hi_check "flags: every --help flag is in the roster" test_help_flags_all_appear_in_roster
  _hi_check "flags: each carries common/flags' help clause" test_flags_carry_their_help_as_a_second_column
  _hi_check "flags: run from inside common/, the tree is .." test_flags_answer_when_run_from_common
  _hi_check "flags: a session is offered only what works there" test_flags_drop_local_subcommands_in_a_session
  _hi_check "flags: a package is offered only what works there" test_flags_drop_what_a_package_lacks
  _hi_check "flags: answered without probing a backend" test_flags_do_not_probe
  _hi_check "flags: a dash word completes hi's options" test_complete_offers_hi_flags_for_a_dash_word
  _hi_check "flags: behind a local command, its own switches" test_flags_behind_a_local_command_are_its_switches
  _hi_check "...through the bash completion" test_complete_offers_a_local_commands_switches
  _hi_check "words: --preview and --use complete their own word" test_complete_the_word_after_preview_and_use
  _hi_check "words: --link, --preset, and --update too" test_complete_the_word_after_link_preset_and_update
  _hi_check "words: --preset's names are configure.sh's" test_preset_words_match_the_presets_table
  _hi_check "words: --shell's names are install.sh's" test_shell_words_match_what_install_takes
  _hi_check "words: the roster and \$_HI_WORD_FLAGS agree" test_word_flags_match_the_words_roster
  _hi_check "words: \$_HI_WORD_FLAGS is common/flags' <word> column" test_word_flags_match_the_flags_table
  _hi_check "words: --preview's subjects agree in all three files" test_preview_subjects_agree_everywhere
  _hi_check "flags: filtered by prefix, never a target" test_complete_flags_filter_by_prefix_and_never_reach_targets

  _hi_h2 "Testing: plugin and overlay completion"
  _hi_check "--disable-plugin lists the plugins, the overlay's too" test_words_plugin_off_lists_the_plugins
  _hi_check "...every word hi.sh's own reading gives" test_words_plugin_off_match_the_table
  _hi_check "--enable-plugin and --edit read the overlay" test_words_plugin_on_and_edit_read_the_overlay

  _hi_suite_end "targets.sh (completion)"
}

run_targets_complete_tests
