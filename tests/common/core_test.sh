#!/usr/bin/env bash
# Unit tests for common/core.sh
# GLOSSARY: HI.30 + HI.34. The single-quoted probe scripts are expanded by the
# *child* shell, which is the whole point (SC2016).
# shellcheck disable=SC2329,SC2016
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

function test_use_ascii_in_a_c_locale() {
  (
    unset LC_ALL LC_CTYPE LANG _HI_ASCII
    LANG=C _hi_use_ascii
  ) || _hi_why
}

function test_use_ascii_not_under_utf8() {
  (
    unset LC_ALL LC_CTYPE LANG _HI_ASCII
    # The brace group is what silences bash's `warning: setlocale` on a host
    # without the locale (FreeBSD has C.UTF-8 and not C.utf8): the assignment
    # is made ahead of a simple command's own redirection, so 2>/dev/null has
    # to wrap the command instead. The case is about the *spelling* reaching
    # _hi_use_ascii's glob, never about the locale existing.
    ! LANG=en_US.UTF-8 _hi_use_ascii &&
      ! { LC_ALL=C.utf8 _hi_use_ascii; } 2>/dev/null # LC_ALL outranks, both spellings count
  ) || _hi_why -6
}

function test_use_ascii_override_beats_the_locale() {
  (
    unset LC_ALL LC_CTYPE LANG
    LANG=en_US.UTF-8 _HI_ASCII=1 _hi_use_ascii &&
      ! LANG=C _HI_ASCII=0 _hi_use_ascii
  ) || _hi_why
}

# the chooser's two sets, via the marks the header suite also matches on
function test_choose_glyphs_picks_a_whole_set() {
  { (
    _HI_ASCII=1
    _hi_choose_glyphs
    [ "$_HI_MARK_OK" = "+" ] && [ "$_HI_MARK_NO" = x ] &&
      [ "$_HI_GLYPH_AHEAD" = "^" ]
  ) && (
    _HI_ASCII=0
    _hi_choose_glyphs
    [ "$_HI_MARK_OK" = "✓" ] && [ "$_HI_MARK_NO" = "✗" ] &&
      [ "$_HI_GLYPH_AHEAD" = "↑" ]
  ); } || _hi_why _HI_MARK_OK _HI_MARK_NO _HI_GLYPH_AHEAD
}

function test_sanitize_leaves_plain_text_alone() {
  _hi_var_is "hello world" _hi_sanitize_var "hello world"
}

function test_sanitize_strips_control_chars_and_backslashes() {
  _hi_var_is "abc" _hi_sanitize_var $'a\tb\\c'
}

# https://no-color.org - the convention is "non-empty means off", so both the
# per-call gates and the source-time palette blanking are asserted, the second
# through a fresh bash: this shell sourced core.sh before the variable was set.
function test_no_color_blanks_the_escape() {
  NO_COLOR=1 _hi_prints "" _hi_color_escape red
}

function test_no_color_beats_the_terminal() {
  ! NO_COLOR=1 TERM=xterm-256color _hi_has_color || _hi_why
}

function test_no_color_empty_means_on() {
  local got
  got="$(NO_COLOR='' _hi_color_escape red)"
  { [ -n "$got" ] && NO_COLOR='' TERM=xterm-256color _hi_has_color; } || _hi_why got
}

function test_no_color_blanks_the_palette_at_source_time() {
  local out
  out="$(env NO_COLOR=1 _HI_HOME="$_HI_HOME" bash -c \
    '. "$_HI_HOME/say-hi/common/core.sh"; printf "%s" "$NC$RED$BRCYAN"')"
  [ -z "$out" ] || _hi_why out
}

# _HI_COLOR_SCHEME (GLOSSARY: HI.50): the twelve names render as a
# truecolor scheme only when the terminal says it can. Every case pins
# _HI_TRUECOLOR rather than reading the developer's own COLORTERM.
function test_has_truecolor_reads_colorterm() {
  local got got2
  _HI_TRUECOLOR="" COLORTERM=truecolor _hi_has_truecolor || _hi_why || return 1
  _HI_TRUECOLOR="" COLORTERM=24bit _hi_has_truecolor || _hi_why || return 1
  ! _HI_TRUECOLOR="" COLORTERM=xterm-256color _hi_has_truecolor || _hi_why || return 1
  ! _HI_TRUECOLOR="" COLORTERM="" _hi_has_truecolor || _hi_why || return 1
  got="$(_HI_TRUECOLOR="" COLORTERM=truecolor _hi_truecolor_flag)"
  got2="$(_HI_TRUECOLOR="" COLORTERM="" _hi_truecolor_flag)"
  [ "$got" = 1 ] && [ "$got2" = 0 ] || _hi_why got got2
}

function test_truecolor_override_wins_both_ways() {
  _HI_TRUECOLOR=1 COLORTERM="" _hi_has_truecolor || _hi_why || return 1
  ! _HI_TRUECOLOR=0 COLORTERM=truecolor _hi_has_truecolor || _hi_why
}

# one SGR: the 16-color pair first, the 24-bit triple after it, the bold bit
# kept for the bright six - so every reader of the leading escape still
# finds what it found before
function test_scheme_escape_keeps_the_16_color_prefix() {
  local red brred got
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_color_escape_var red red
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_color_escape_var brred brred
  got="$(_HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_color_escape red)"
  [ "$red" = '\e[0;31;38;2;243;139;168m' ] && [ "$brred" = '\e[1;31;38;2;243;119;153m' ] && [ "$got" = $'\e[0;31;38;2;243;139;168m' ] || _hi_why got red brred
}

function test_scheme_is_inert_without_truecolor() {
  local out
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=0 _hi_color_escape_var out red
  [ "$out" = '\e[0;31m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=0 _hi_color_hex out red
  [ -z "$out" ] || _hi_why out
}

function test_scheme_is_inert_under_no_color() {
  NO_COLOR=1 _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_prints "" _hi_color_escape red
}

function test_unknown_scheme_falls_back_to_16_color() {
  _HI_COLOR_SCHEME=solarized _HI_TRUECOLOR=1 _hi_var_is '\e[1;36m' _hi_color_escape_var brcyan
}

function test_scheme_hex_is_six_hex_digits_for_every_slot() {
  local scheme i hex
  for scheme in "$_HI_TEST_SCHEME24" "$_HI_TEST_SCHEME48"; do
    i=0
    while [ "$i" -lt "${#_HI_COLOR_NAMES[@]}" ]; do
      _HI_COLOR_SCHEME="$scheme" _HI_TRUECOLOR=1 _hi_scheme_hex hex "$i"
      [ "${#hex}" -eq 6 ] || _hi_why hex || return 1
      case "$hex" in *[!0-9a-f]*) _hi_why hex || return 1 ;; esac
      i=$((i + 1))
    done
  done
}

# the exported palette and the by-name escape share one primitive, so a
# fresh shell under a scheme assigns $RED exactly what _hi_color_escape red
# prints - preview.sh's reverse map depends on that
function test_palette_vars_agree_with_color_escape_under_a_scheme() {
  local out dir="$_HI_WORKDIR/scheme-overlay"
  mkdir -p "$dir"
  printf '[scheme]\ncolors = "%s"\n' "$_HI_TEST_SCHEME24" >"$dir/colors"
  out="$(env _HI_CONFIG_DIR="$dir" _HI_TRUECOLOR=1 _HI_HOME="$_HI_HOME" bash -c '
    . "$_HI_HOME/say-hi/common/core.sh"
    . "$_HI_HOME/say-hi/scripts/lib.sh"
    for n in RED GREEN YELLOW BLUE PURPLE CYAN BRRED BRGREEN BRYELLOW BRBLUE BRPURPLE BRCYAN; do
      eval "v=\$$n"; printf "%b" "$v"
    done | od -An -c | tr -d " \n"
    printf "|"
    for n in "${_HI_COLOR_NAMES[@]:0:12}"; do _hi_color_escape "$n"; done | od -An -c | tr -d " \n"')"
  [ -n "${out%%|*}" ] && [ "${out%%|*}" = "${out#*|}" ] && [[ "${out%%|*}" == *"38;2;"* ]] || _hi_why out
}

# the colors file's [scheme] and [palette] are the two variables: colors then
# packages as one word list, installed then missing as one ramp, and a file
# with neither, the shipped one among them, leaves both empty
function test_color_tables_read_the_colors_file() {
  local f="$_HI_WORKDIR/colors.tables" got got2 got3
  printf '[username]\nroot = "red"\n\n[scheme]\ncolors = "%s"\npackages = "%s"\n\n[palette]\ninstalled = ["cyan", "green", "brcyan", "brgreen"]\nmissing   = ["blue", "magenta", "bryellow", "brred"]\n' \
    "${_HI_TEST_SCHEME48:0:167}" "${_HI_TEST_SCHEME48:168}" >"$f"
  got="$(
    _hi_color_tables "$f"
    _hi_scheme_words n
    printf '%s|%s|%s' "$n" "$_HI_COLOR_SCHEME" "$_HI_PACKAGES_PALETTE"
  )"
  got2="$(
    _hi_color_tables "$_HI_ROOT/config/colors"
    printf '%s|%s' "$_HI_COLOR_SCHEME" "$_HI_PACKAGES_PALETTE"
  )"
  got3="$(
    _hi_color_tables "$_HI_WORKDIR/colors.none"
    printf '%s|%s' "$_HI_COLOR_SCHEME" "$_HI_PACKAGES_PALETTE"
  )"
  [ "$got" = "48|$_HI_TEST_SCHEME48|cyan green brcyan brgreen blue magenta bryellow brred" ] &&
    [ "$got2" = "|" ] && [ "$got3" = "|" ] || _hi_why got got2 got3
}

# the hash is untouched by a scheme: a name, never a hex
function test_hash_color_ignores_the_scheme() {
  local got got2
  got="$(_HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_hash_color prod-db)"
  got2="$(_hi_hash_color prod-db)"
  [ "$got" = "$got2" ] || _hi_why got got2
}

# _HI_TEST_SCHEME24/_HI_TEST_SCHEME48: tests/lib/fixtures.sh, shared with header_test.sh

function test_scheme_words_counts_a_list() {
  local n
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _hi_scheme_words n
  [ "$n" -eq 24 ] || _hi_why n || return 1
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME48" _hi_scheme_words n
  [ "$n" -eq 48 ] || _hi_why n || return 1
  _HI_COLOR_SCHEME="F38BA8 ${_HI_TEST_SCHEME24#* }" _hi_scheme_words n
  [ "$n" -eq 24 ] || _hi_why n || return 1
  # twelve words: not a scheme
  _HI_COLOR_SCHEME="${_HI_TEST_SCHEME24% * * * * * * * * * * * *}" _hi_scheme_words n
  [ "$n" -eq 0 ] || _hi_why n || return 1
  _HI_COLOR_SCHEME=solarized _hi_scheme_words n
  [ "$n" -eq 0 ] || _hi_why n || return 1
  _HI_COLOR_SCHEME="" _hi_scheme_words n
  [ "$n" -eq 0 ] || _hi_why n || return 1
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24 cd3131" _hi_scheme_words n
  [ "$n" -eq 0 ] || _hi_why n || return 1
  _HI_COLOR_SCHEME="zzzzzz ${_HI_TEST_SCHEME24#* }" _hi_scheme_words n
  [ "$n" -eq 0 ] || _hi_why n || return 1
  _HI_COLOR_SCHEME="$(printf '%s' "$_HI_TEST_SCHEME24" | tr ' ' ',')" _hi_scheme_words n
  [ "$n" -eq 0 ] || _hi_why n
}

# the first word paints red, with the 16-color half in front as ever
function test_scheme_list_of_twenty_four_renders() {
  local out
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_color_escape_var out red
  [ "$out" = '\e[0;31;38;2;243;139;168m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="F38BA8 ${_HI_TEST_SCHEME24#* }" _HI_TRUECOLOR=1 _hi_color_escape_var out red
  [ "$out" = '\e[0;31;38;2;243;139;168m' ] || _hi_why out
}

# slot 24 is red again: the second bank under a 48-word list, the first bank
# under everything else - and always red's 16-color half
function test_scheme_second_bank_folds_without_48_words() {
  local a b c
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME48" _HI_TRUECOLOR=1 _hi_color_escape_at a 24
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_color_escape_at b 24
  _HI_COLOR_SCHEME=solarized _HI_TRUECOLOR=1 _hi_color_escape_at c 24
  [ "$a" = '\e[0;31;38;2;205;49;49m' ] && [ "$b" = '\e[0;31;38;2;243;139;168m' ] && [ "$c" = '\e[0;31m' ] || _hi_why a b c
}

# a list that is not one is an unknown scheme: 16 colors for the sixteen's
# names, no complaint here
function test_scheme_bad_list_falls_back_to_16_color() {
  local out
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24 cd3131" _HI_TRUECOLOR=1 _hi_color_escape_var out red
  [ "$out" = '\e[0;31m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="zzzzzz ${_HI_TEST_SCHEME24#* }" _HI_TRUECOLOR=1 _hi_color_escape_var out brcyan
  [ "$out" = '\e[1;36m' ] || _hi_why out
}

# scripts/lib.sh's three readers of the setting, tested beside the primitive
# they wrap (test_lib.sh sources lib.sh)
function test_scheme_ok_takes_names_and_lists() {
  _hi_scheme_ok "$_HI_TEST_SCHEME24" && _hi_scheme_ok "$_HI_TEST_SCHEME48" || _hi_why || return 1
  # hi ships no named schemes, so a name is just a word
  ! _hi_scheme_ok catppuccin || _hi_why || return 1
  ! _hi_scheme_ok solarized || _hi_why || return 1
  ! _hi_scheme_ok custom || _hi_why || return 1
  ! _hi_scheme_ok "$_HI_TEST_SCHEME24 cd3131" || _hi_why || return 1
  ! _hi_scheme_ok "" || _hi_why
}

# _hi_ramp_ok is the one judge of $_HI_PACKAGES_PALETTE - header.sh falls
# back on it per render, doctor.sh and the previews report off it - so the
# grammar is pinned here, beside the vocabulary it checks against.
function test_ramp_ok_takes_eight_color_names() {
  _hi_ramp_ok "$_HI_TEST_RAMP" || _hi_why || return 1
  _hi_ramp_ok "cyan green brcyan brgreen blue magenta bryellow brred" || _hi_why || return 1
  # the twelve extras are names too
  _hi_ramp_ok "orange pink teal lime violet salmon gold sky" || _hi_why || return 1
  ! _hi_ramp_ok "" || _hi_why || return 1
  ! _hi_ramp_ok cool || _hi_why || return 1
  ! _hi_ramp_ok "cyan green brcyan brgreen" || _hi_why || return 1
  ! _hi_ramp_ok "$_HI_TEST_RAMP brred" || _hi_why || return 1
  ! _hi_ramp_ok "cyan green brcyan brgreen blue magenta bryellow nosuch" || _hi_why || return 1
  # a doubled space leaves an empty word, which no name matches
  ! _hi_ramp_ok "cyan  green brcyan brgreen blue magenta bryellow brred" || _hi_why || return 1
  # every byte a name cannot hold is refused before the walk, so nothing here
  # can glob against the working directory or reach a `case` as a pattern
  ! _hi_ramp_ok "* * * * * * * *" || _hi_why || return 1
  ! _hi_ramp_ok "cyan green brcyan brgreen blue magenta bryellow BRRED" || _hi_why || return 1
  ! _hi_ramp_ok "cyan;green brcyan brgreen blue magenta bryellow brred" || _hi_why
}

# a .d directory's allow list (HI.58): plain names ride, and a dotfile, a
# backup, an editor's leftovers, or a name no shell word could be never do
function test_dir_member_ok_takes_plain_names_only() {
  local n
  for n in 10-lang lang box_2 init.fish A1; do
    _hi_dir_member_ok "$n" || _hi_why n || return 1
  done
  for n in '' .10-lang.swp 10-lang~ 10-lang.bak x.orig x.rej x.tmp -x '10 lang' 'a*'; do
    ! _hi_dir_member_ok "$n" || _hi_why n || return 1
  done
}

# _hi_flag_word's three answers, one home now for hi.sh and scripts/ alike:
# a joined word (0), the next argument (2, the caller shifts again), and a
# bare flag with nothing after it (1, the variable untouched)
function test_flag_word_takes_joined_next_or_nothing() {
  local w="" rc=0
  _hi_flag_word w --use=docker extra && [ "$w" = docker ] || _hi_why w || return 1
  _hi_flag_word w --use podman || rc=$?
  [ "$rc" -eq 2 ] && [ "$w" = podman ] || _hi_why rc w || return 1
  rc=0
  _hi_flag_word w --use || rc=$?
  [ "$rc" -eq 1 ] && [ "$w" = podman ] || _hi_why rc w
}

# ...and the label the previews and hi --doctor print for it, the three
# shapes _hi_scheme_label prints for a scheme
function test_ramp_label_names_every_shape() {
  local l
  _HI_PACKAGES_PALETTE="" _hi_ramp_label l
  [ "$l" = default ] || _hi_why l || return 1
  _HI_PACKAGES_PALETTE="$_HI_TEST_RAMP" _hi_var_is custom _hi_ramp_label || return 1
  _HI_PACKAGES_PALETTE=mono _hi_var_is "mono (ignored - not eight color names)" _hi_ramp_label
}

function test_scheme_label_names_every_shape() {
  local l
  _HI_COLOR_SCHEME="" _hi_scheme_label l
  [ "$l" = default ] || _hi_why l || return 1
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _hi_scheme_label l
  [ "$l" = "custom (24)" ] || _hi_why l || return 1
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME48" _hi_var_is "custom (48)" _hi_scheme_label || return 1
  _HI_COLOR_SCHEME=solarized _hi_var_is "solarized (ignored - not a scheme)" _hi_scheme_label
}

# _hi_cecho's %b is for the palette; the text goes through %s. What it prints
# is a target's or ssh's words as often as hi's - _hi_report_failure feeds a
# connect errlog through it - so a backslash a target wrote has to come out a
# backslash, and a literal `\e]0;` in a banner has to stay text rather than
# retitle the client's terminal. The colors, still '\e' strings, still expand.
function test_cecho_prints_the_text_verbatim() {
  local got
  local in='C:\Users\new \e]0;x\a %s' out
  out="$(_hi_cecho "$in" "" 1)"
  got="$(_hi_rendered "$NC")"
  [ "$out" = "$in$got" ] || _hi_why got out in
}

function test_cecho_still_expands_the_palette() {
  local out got
  out="$(_hi_cecho x "$RED" 1)"
  got="$(_hi_rendered "${RED}x$NC")"
  [ "$out" = "$got" ] || _hi_why got out
}

function test_hash_color_matches_hand_computed_bucket() {
  local got
  # ord('a')=97, 97 % 24 == 1 -> _HI_COLOR_NAMES[1] == green
  got="$(_hi_hash_color a)"
  [ "$got" = "green" ] || _hi_why got || return 1
  # ord('a')+ord('b')=97+98=195, 195 % 24 == 3 -> _HI_COLOR_NAMES[3] == blue
  _hi_prints "blue" _hi_hash_color ab || return 1
  # ord('m')=109, 109 % 24 == 13 -> the extras are in the hash's range
  _hi_prints "pink" _hi_hash_color m
}

# The twelve extras: a 16-color pair of their own (orange is bright yellow
# there), a built-in hex under no scheme on a truecolor terminal, the
# scheme's word under a scheme, and the base name for %F{}/set_color.
function test_extra_names_render_by_fallback_and_hex() {
  local out
  _HI_COLOR_SCHEME="" _HI_TRUECOLOR=0 _hi_color_escape_var out orange
  [ "$out" = '\e[1;33m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="" _HI_TRUECOLOR=1 _hi_color_escape_var out orange
  [ "$out" = '\e[1;33;38;2;255;140;0m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="" _HI_TRUECOLOR=1 _hi_color_escape_var out red
  [ "$out" = '\e[0;31m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME=solarized _HI_TRUECOLOR=1 _hi_color_escape_var out teal
  [ "$out" = '\e[0;36;38;2;32;178;170m' ] || _hi_why out || return 1
  # a list whose thirteenth word is not the built-in orange, so the assertion
  # tells "the list's word for an extra" from "the built-in one"
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME12 fd971f${_HI_TEST_SCHEME24#"$_HI_TEST_SCHEME12 ff8c00"}" _HI_TRUECOLOR=1 _hi_color_escape_var out orange
  [ "$out" = '\e[1;33;38;2;253;151;31m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME48" _HI_TRUECOLOR=1 _hi_var_is '\e[1;33;38;2;224;123;57m' _hi_color_escape_at 36
}

function test_color_base_names_the_16_color_half() {
  local b
  _hi_color_base b orange
  [ "$b" = bryellow ] || _hi_why b || return 1
  _hi_color_base b teal
  [ "$b" = cyan ] || _hi_why b || return 1
  _hi_color_base b lavender
  [ "$b" = brmagenta ] || _hi_why b || return 1
  _hi_var_is brred _hi_color_base brred || return 1
  _hi_var_is nosuch _hi_color_base nosuch
}

# every extra has a hex of its own in the default table and in a list of the
# user's own, none repeats one of the first twelve's within a table, and the
# fallback string covers every slot
function test_extra_names_have_a_hex_in_every_table() {
  local scheme i j hex other
  [ "${#_HI_COLOR_FALLBACK}" -eq $((${#_HI_COLOR_NAMES[@]} * 3 - 1)) ] || _hi_why _HI_COLOR_FALLBACK _HI_COLOR_NAMES || return 1
  for scheme in "" "$_HI_TEST_SCHEME24" "$_HI_TEST_SCHEME48"; do
    i=12
    while [ "$i" -lt 24 ]; do
      _HI_COLOR_SCHEME="$scheme" _HI_TRUECOLOR=1 _hi_scheme_hex hex "$i"
      [ "${#hex}" -eq 6 ] || _hi_why hex || return 1
      j=0
      while [ "$j" -lt 12 ]; do
        _HI_COLOR_SCHEME="$scheme" _HI_TRUECOLOR=1 _hi_scheme_hex other "$j"
        [ "$hex" != "$other" ] || _hi_why hex other || return 1
        j=$((j + 1))
      done
      i=$((i + 1))
    done
  done
}

# fish is handed the base name beside the hex: set_color knows no orange
function test_prompt_colors_hand_fish_the_base_name() {
  _HI_USER_COLOR=orange _HI_HOST_COLOR=red _HI_TRUECOLOR=1 _hi_prints $'ff8c00 bryellow\nred' _hi_prompt_colors
}

function test_override_color_exact_match() { _hi_colors_say red '[username]\nalice = "red"\n' _hi_override_color username alice; }

function test_override_color_no_match_fails() {
  local colors="$_HI_WORKDIR/colors.nomatch"
  printf '[username]\nalice = "red"\n' >"$colors"
  ! _HI_COLORS="$colors" _hi_override_color username bob || _hi_why colors
}

function test_override_color_localuser_special_case() { local _HI_LOCAL_USER=testuser && _hi_colors_say cyan '[username]\nLOCALUSER = "cyan"\n' _hi_override_color username testuser; }

function test_override_color_localhostname_special_case() { local _HI_LOCAL_HOSTNAME=testhost && _hi_colors_say magenta '[hostname]\nLOCALHOSTNAME = "magenta"\n' _hi_override_color hostname testhost; }

# A row's optional fourth column - that pin's own 24-bit color. It comes back
# joined to the name, "<color>#<rrggbb>", from every reader of the file: the
# exact pin, the pattern row, and the hosttag alike.
function test_pin_hex_joins_the_name() {
  local got
  local colors="$_HI_WORKDIR/colors.hex"
  printf '[username]\nalice = "red 3ba55d"\n[hostname]\n"10.0.1.*" = "blue 102030"\n[hosttag]\nprod = "brred ff5f5f"\n' >"$colors"
  got="$(_HI_COLORS="$colors" _hi_colors_lookup username alice)"
  [ "$got" = 'red#3ba55d' ] || _hi_why got colors || return 1
  got="$(_HI_COLORS="$colors" _hi_colors_pattern hostname 10.0.1.7)"
  [ "$got" = 'blue#102030' ] || _hi_why got colors || return 1
  _HI_COLORS="$colors" _hi_prints 'brred#ff5f5f' _hi_override_color hosttag prod || return 1
  _HI_COLORS="$colors" _hi_prints 'red#3ba55d' _hi_resolve_color username alice
}

# a leading `#` is how a hex is usually written down, and the digits are
# read in either case
function test_pin_hex_accepts_a_leading_hash_and_either_case() {
  local colors="$_HI_WORKDIR/colors.hexhash"
  printf '[username]\nalice = "red #FF00AA"\n' >"$colors"
  _HI_COLORS="$colors" _hi_prints 'red#FF00AA' _hi_colors_lookup username alice
}

# The pinned hex is the escape's 24-bit half and outranks the scheme, while
# the 16-color pair stays the third column's - which is all a terminal
# without truecolor is given.
function test_pin_hex_paints_the_escape_over_the_scheme() {
  local out
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_color_escape_var out 'red#3ba55d'
  [ "$out" = '\e[0;31;38;2;59;165;93m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="" _HI_TRUECOLOR=1 _hi_color_escape_var out 'brgreen#3ba55d'
  [ "$out" = '\e[1;32;38;2;59;165;93m' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=0 _hi_var_is '\e[0;31m' _hi_color_escape_var 'red#3ba55d' || return 1
  NO_COLOR=1 _HI_TRUECOLOR=1 _hi_prints "" _hi_color_escape 'red#3ba55d' || return 1
  # the name half still has to be one of the twenty-four: it is the escape's
  # 16-color half, so an unknown name resets exactly as it does without a hex
  _HI_TRUECOLOR=1 _hi_var_is "$NC" _hi_color_escape_var 'nosuch#3ba55d'
}

# zsh's %F{#..} and fish's set_color take the hex; both take the base name,
# which is the third column's and never carries the pin
function test_pin_hex_reaches_the_hex_and_base_readers() {
  local out
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=1 _hi_color_hex out 'red#3ba55d'
  [ "$out" = '3ba55d' ] || _hi_why out || return 1
  _HI_COLOR_SCHEME="$_HI_TEST_SCHEME24" _HI_TRUECOLOR=0 _hi_color_hex out 'red#3ba55d'
  [ -z "$out" ] || _hi_why out || return 1
  _hi_var_is bryellow _hi_color_base 'orange#3ba55d' || return 1
  _HI_USER_COLOR='orange#fd971f' _HI_HOST_COLOR=red _HI_TRUECOLOR=1 _hi_prints $'fd971f bryellow\nred' _hi_prompt_colors
}

# _hi_toml_rows_probe - _hi_toml_row over the lines a data file can hold, a
# line each as "<status>|<key>|<value>": bare and quoted keys, a string, an
# array, padding, a comment behind the value, a # inside a string, and what
# is no row at all
function _hi_toml_rows_probe() {
  local l k v
  while IFS= read -r l; do
    k="" v=""
    _hi_toml_row "$l" k v
    printf '%s|%s|%s\n' "$?" "$k" "$v"
  done <<'ROWS'
bat = ["batcat", "ccat"]
direnv = []
  "g++"   =   [ "c++","clang++" ]   # a note
prod-db = "brred ff5f5f"
"10.0.1.*" = "red" # a subnet
tagged = "red #ff0000"
# a comment
[table]
[table.required]
bare words
old,row,red
n = 1
t = true
s = "unclosed
= "no key"
ROWS
}

function test_toml_row_reads_the_subset() {
  local want
  want="0|bat|batcat,ccat
0|direnv|
0|g++|c++,clang++
0|prod-db|brred ff5f5f
0|10.0.1.*|red
0|tagged|red #ff0000
1||
1||
1||
1||
1||
1||
1||
1||
1||"
  _hi_prints "$want" _hi_toml_rows_probe
}

function test_zsh_toml_row_agrees_with_bash() {
  local zsh_out got
  zsh_out="$(zsh -c "source '$_HI_ROOT/common/core.sh'; $(declare -f _hi_toml_rows_probe); _hi_toml_rows_probe")"
  got="$(_hi_toml_rows_probe)"
  [ "$zsh_out" = "$got" ] || _hi_because "$zsh_out"
}

# A colors file is hand-written: a typo in the hex field costs the row its
# hex, never its color.
function test_pin_hex_ignores_a_malformed_hex_field() {
  local colors="$_HI_WORKDIR/colors.hexbad"
  printf '[username]\na = "red zzz"\nb = "red 12345"\nc = "red 12345g"\ne = "red"\nf = "red #"\n' >"$colors"
  local name
  for name in a b c e f; do
    _HI_COLORS="$colors" _hi_prints red _hi_colors_lookup username "$name" || return 1
  done
}

# anything after the hex is a note, not part of it, in the string or behind it
function test_pin_hex_ignores_trailing_text() {
  local got got2
  local colors="$_HI_WORKDIR/colors.hextail"
  printf '[username]\nd = "red 3ba55d the office box"\ng = "red #3BA55D" # a note\n' >"$colors"
  got="$(_HI_COLORS="$colors" _hi_colors_lookup username d)"
  got2="$(_HI_COLORS="$colors" _hi_colors_lookup username g)"
  [ "$got" = 'red#3ba55d' ] && [ "$got2" = 'red#3BA55D' ] || _hi_why got got2 colors
}

# A [type] line scopes every row under it: one name pinned under two types
# answers each type with its own color, a type named twice, which TOML
# would refuse, is read both times, and a row above the first table belongs
# to no type at all
function test_colors_rows_are_scoped_to_their_section() {
  local got got2 got3
  local colors="$_HI_WORKDIR/colors.sections"
  printf 'shared = "yellow"\n[hostname]\nshared = "red"\n[username] # a note\nshared = "blue"\n[hostname]\nlate = "green"\n' >"$colors"
  got="$(_HI_COLORS="$colors" _hi_colors_lookup hostname shared)"
  got2="$(_HI_COLORS="$colors" _hi_colors_lookup username shared)"
  got3="$(_HI_COLORS="$colors" _hi_colors_lookup hostname late)"
  { [ "$got" = red ] && [ "$got2" = blue ] && [ "$got3" = green ] && ! _HI_COLORS="$colors" _hi_colors_lookup hosttag shared; } || _hi_why got got2 got3 colors
}

# comments and blank lines are skipped wherever they sit, indented and padded
# rows read the same, a name in quotes is the name, and the rows of the two
# formats before this one pin nothing
function test_colors_skips_comments_blanks_and_old_rows() {
  local got got2
  local colors="$_HI_WORKDIR/colors.skips"
  printf '# a note\n\n[hostname]\n  # an indented note\n\n  box   =   "cyan"\n"a.b"="red"\nhostname,old,red\nolder blue\n' >"$colors"
  got="$(_HI_COLORS="$colors" _hi_colors_lookup hostname box)"
  got2="$(_HI_COLORS="$colors" _hi_colors_lookup hostname a.b)"
  { [ "$got" = cyan ] &&
    [ "$got2" = red ] &&
    ! _HI_COLORS="$colors" _hi_colors_lookup hostname old &&
    ! _HI_COLORS="$colors" _hi_colors_lookup hostname older &&
    ! _HI_COLORS="$colors" _hi_colors_lookup hostname '#'; } || _hi_why got got2 colors
}

# a pattern row is a hostname glob: the pattern reader matches it, the exact
# reader does not, and an exact row is never a pattern
function test_colors_pattern_row_is_a_glob() {
  local got got2 got3
  local colors="$_HI_WORKDIR/colors.pattern"
  printf '[hostname]\n"web-?" = "blue"\nweb-1 = "red"\n' >"$colors"
  got="$(_HI_COLORS="$colors" _hi_colors_pattern hostname web-2)"
  got2="$(_HI_COLORS="$colors" _hi_colors_pattern hostname web-1)"
  got3="$(_HI_COLORS="$colors" _hi_colors_lookup hostname web-1)"
  { [ "$got" = blue ] &&
    [ "$got2" = blue ] &&
    [ "$got3" = red ] &&
    ! _HI_COLORS="$colors" _hi_colors_lookup hostname web-2 &&
    ! _HI_COLORS="$colors" _hi_colors_pattern hostname web-10; } || _hi_why got got2 got3 colors
}

# _hi_colors_scan reuses the rows a caller's batch loaded once - a file
# changed after the load goes unseen - and without a batch reads the file
# itself, into rows of its own that leave the caller's alone
function _hi_colors_batch_probe() {
  local _HI_COLORS_BATCH=1 _HI_COLORS_ROWS="" batched unbatched
  _hi_colors_load
  printf '[username]\nalice = "blue"\n' >"$_HI_COLORS"
  _hi_colors_scan username alice '' batched
  _HI_COLORS_BATCH=0
  _hi_colors_scan username alice '' unbatched
  printf '%s|%s|%s' "$batched" "$unbatched" "${_HI_COLORS_ROWS//$'\x1f'/,}"
}

function test_colors_scan_reads_a_batch_once() {
  local colors="$_HI_WORKDIR/colors.batch"
  printf '[username]\nalice = "red"\n' >"$colors"
  _HI_COLORS="$colors" _hi_prints "red|blue|username,alice,red," _hi_colors_batch_probe
}

function test_zsh_pin_hex_agrees_with_bash() {
  local colors="$_HI_WORKDIR/colors.hexzsh"
  printf '[username]\nalice = "orange 3ba55d"\n' >"$colors"
  _hi_shell_agrees "export _HI_COLORS='$colors' _HI_TRUECOLOR=1
    c=\"\$(_hi_colors_lookup username alice)\"
    _hi_color_escape_var e \"\$c\"; _hi_color_hex h \"\$c\"; _hi_color_base b \"\$c\"
    printf '%s|%s|%s|%s' \"\$c\" \"\$e\" \"\$h\" \"\$b\"" || _hi_why colors c e h
}

# The one ssh_config every tag case reads. Built once by run_core_tests, and
# $_HI_SSH_TAG_FIXTURE holds the path from then on - the zsh-agreement cases
# reach the same file through _hi_in_shell's constant _HI_SSH_CONFIG.
_HI_SSH_TAG_FIXTURE=""

# _hi_colors_say <want> <rows> <cmd...> - what <cmd> prints over a colors file
# of <rows>, and the tag fixture as the ssh config
function _hi_colors_say() {
  local want="$1" rows="$2" colors="$_HI_WORKDIR/colors"
  shift 2
  printf '%b' "$rows" >"$colors"
  _HI_SSH_CONFIG="$_HI_SSH_TAG_FIXTURE" _HI_COLORS="$colors" _hi_prints "$want" "$@"
}

function _hi_ssh_tag_fixture() {
  local f="$_HI_WORKDIR/ssh_config"
  cat >"$f" <<'EOF'
# Tags: prod, web
Host myhost
    HostName 1.2.3.4

Host untaggedhost
    HostName 5.6.7.8

# Tags= dev
Host devhost otheralias
    HostName 9.9.9.9

# Tags: lower
host lowerhost
    HostName 10.10.10.10

# Tags: prod
Host prod-*
    HostName 11.11.11.11

# Tags: staging
Match host staging-*, staging2-*
    HostName 12.12.12.12

Host wilduntagged-*
    HostName 13.13.13.13

# Tags: excluded
Host web-* !web-99
    HostName 14.14.14.14

# Tags: bastion
Match host bastion-* user deploy
    HostName 15.15.15.15

# Tags: nobody
Match user nobody
    HostName 16.16.16.16

Host afternobody
    HostName 17.17.17.17

# Tags: canary
Match host canary-* localuser build
    HostName 18.18.18.18

# Tags: robot
Match host robot-* exec "true"
    HostName 19.19.19.19

# Tags: lastword
Match host lastcall-* canonical final
    HostName 20.20.20.20
EOF
  printf '%s' "$f"
}

# common/zsh.zsh sources core.sh directly, so its functions run in zsh too - and
# three zsh differences each break something silently: `${name:i:1}` is a
# history modifier there, $BASH_REMATCH is never populated, and an unquoted
# `$var` is not word-split. All three are invisible to a bash-only suite, so
# these cases run the real functions in a real zsh and compare with bash's
# answer; the point is that the two agree.

function _hi_in_shell() {
  local shell="$1" script="$2"
  env _HI_HOME="$_HI_HOME" _HI_SSH_CONFIG="$_HI_WORKDIR/ssh_config" \
    "$shell" -c "source \"\$_HI_HOME/say-hi/common/core.sh\"; $script" 2>&1
}

function _hi_shell_agrees() {
  local script="$1" a b
  a="$(_hi_in_shell bash "$script")"
  b="$(_hi_in_shell zsh "$script")"
  [ -n "$a" ] && [ "$a" = "$b" ] || _hi_because "bash said [$a], zsh said [$b], to: $script"
}

# _hi_elapsed's shell arithmetic gives awk's %.3f: integers, six and nine
# places, a leading zero, a negative difference, and the awk it falls back
# to for a value that is no plain decimal. A difference on a half
# millisecond rounds up here where awk's double may round down, so the grid
# keeps off those.
function test_elapsed_matches_awk() {
  local a b want got
  for a in 0 100 0123.5 1793362192.949459 1793362192.892534501 1793362192.999999; do
    for b in 0 103 124 1793362192.980899 1793362192.914272262 1793362194.777039 1793362193.0012; do
      got="$(_hi_elapsed "$a" "$b")"
      want="$(awk -v a="$a" -v b="$b" 'BEGIN { printf "%.3f", b - a }')"
      [ "$got" = "$want" ] || _hi_because "$b - $a: $got, awk says $want" || return 1
    done
  done
  _hi_prints 3.000 _hi_elapsed x 3 || return 1
  _hi_prints 500.000 _hi_elapsed 1.5e3 2000
}

function test_sum_matches_awk() {
  local got
  got="$(_hi_sum 0.107 0.013)"
  [ "$got" = 0.120 ] || _hi_because "two legs: $got" || return 1
  got="$(_hi_sum 0 0)"
  [ "$got" = 0.000 ] || _hi_because "nothing timed: $got" || return 1
  _hi_prints 3.751 _hi_sum 1.5 2.25 0.001 || return 1
  _hi_prints -0.800 _hi_sum -1 0.2
}

# _hi_du_size tries --apparent-size and drops it for the shell where du
# answers nothing to it; the size is the last line's first word, a leading
# blank (BSD's) and all
function test_du_size_drops_a_flag_du_refuses() {
  local bin="$_HI_WORKDIR/du-bsd" got
  _hi_script "$bin/du" '#!/bin/sh' 'case " $* " in *" --apparent-size "*) echo "du: illegal option" >&2; exit 1 ;; esac' \
    'printf " 12K\tx\n 34K\ttotal\n"'
  got="$(
    unset _HI_DU_FLAGS
    PATH="$bin:$PATH" _hi_du_size x
    printf '[%s]' "${_HI_DU_FLAGS-unset}"
  )"
  [ "$got" = $'34K\n[]' ] || _hi_because "a du without the flag: $got"
}

function test_du_size_keeps_a_flag_du_takes() {
  local bin="$_HI_WORKDIR/du-gnu" got
  _hi_script "$bin/du" '#!/bin/sh' 'case " $* " in *" --apparent-size "*) printf "56K\tx\n78K\ttotal\n" ;; *) printf "1K\ttotal\n" ;; esac'
  got="$(
    unset _HI_DU_FLAGS
    PATH="$bin:$PATH" _hi_du_size x
    PATH="$bin:$PATH" _hi_du_size x
    printf '[%s]' "${_HI_DU_FLAGS-unset}"
  )"
  [ "$got" = $'78K\n78K\n[--apparent-size]' ] || _hi_because "a du with the flag: $got"
}

# _hi_signal refuses a target or an owner of 1 or below before it reads
# anything. A stub kill records what would have gone out, so a broken guard
# sends nothing here either.
function test_signal_refuses_one_and_below() {
  local got
  got="$(
    function kill() { printf 'sent: %s\n' "$*"; }
    for t in -1 0 1 -0 01 '' x; do
      ! _hi_signal TERM "$t" "$$" || printf 'took the target [%s]\n' "$t"
    done
    for o in -1 0 1 01 ''; do
      ! _hi_signal TERM "$$" "$o" || printf 'took the owner [%s]\n' "$o"
    done
  )"
  [ -z "$got" ] || _hi_because "refused not all of them: $got"
}

# a number whose process has ended and been reaped is no longer the one meant
function test_signal_skips_an_ended_process() {
  local pid got
  (exit 0) &
  pid=$!
  wait "$pid"
  got="$(
    function kill() { printf 'sent: %s\n' "$*"; }
    _hi_signal TERM "$pid" "$$" || printf 'refused\n'
  )"
  [ "$got" = refused ] || _hi_because "the ended $pid, as a descendant of $$: $got"
}

# a live process is signalled for the owner it descends from, or for text its
# command line holds, and refused for any other: <other> leads a group of its
# own, which this suite's group, <mine>'s, is not
function test_signal_reaches_only_its_own() {
  local mine other why=""
  sleep 300 &
  mine=$!
  other="$(
    set -m
    sleep 300 >/dev/null 2>&1 &
    printf '%s' "$!"
  )" 2>/dev/null
  # a fork holds bash's own command line until its exec
  _hi_poll_bool 50 0.1 _hi_signal 0 "$other" 'sleep 300' || why+="$other never ran sleep 300; "
  ! _hi_signal TERM "$mine" "$other" || why+="signalled $mine for $other, in no group or line of descent of its; "
  ! _hi_signal TERM "$other" no-such-command || why+="signalled $other for a command line it does not hold; "
  _hi_signal TERM "$other" 'sleep 300' || why+="refused $other, whose command line is sleep 300; "
  _hi_signal TERM "$mine" "$$" || why+="refused $mine, a descendant of $$; "
  [ -z "$why" ] || why+="the processes then: $(_hi_proc_table "$$")"
  # a guard that sent nothing leaves no sleep behind
  _hi_signal KILL "$mine" "$$" || :
  _hi_signal KILL "$other" 'sleep 300' || :
  wait "$mine" 2>/dev/null || :
  [ -z "$why" ] || _hi_because "$why"
}

# _hi_core_begin - what every part of this suite starts from, and the tally
function _hi_core_begin() {
  _hi_workdir sharedtest
  _HI_SSH_TAG_FIXTURE="$(_hi_ssh_tag_fixture)"
  _hi_suite_begin
}

function run_core_tests() {
  _hi_core_begin

  _hi_h1 "Testing common/core.sh"

  _hi_h2 "Testing: _hi_use_ascii / _hi_choose_glyphs"
  _hi_check "C locale means ASCII" test_use_ascii_in_a_c_locale
  _hi_check "UTF-8 keeps the glyphs" test_use_ascii_not_under_utf8
  _hi_check "_HI_ASCII beats the locale" test_use_ascii_override_beats_the_locale
  _hi_check "The chooser swaps whole sets" test_choose_glyphs_picks_a_whole_set

  _hi_h2 "Testing: _hi_sanitize_var"
  _hi_check "Leaves plain text alone" test_sanitize_leaves_plain_text_alone
  _hi_check "Strips control chars and backslashes" test_sanitize_strips_control_chars_and_backslashes

  _hi_h2 "Testing: _hi_color_escape"
  _hi_check_eq "Red matches \$RED" "$(_hi_rendered "$RED")" _hi_color_escape red
  _hi_check_eq "Brcyan matches \$BRCYAN" "$(_hi_rendered "$BRCYAN")" _hi_color_escape brcyan
  _hi_check_eq "Unknown name resets" "$(_hi_rendered "$NC")" _hi_color_escape not-a-real-color

  _hi_h2 "Testing: NO_COLOR"
  _hi_check "Blanks the escape" test_no_color_blanks_the_escape
  _hi_check "Beats the terminal's yes" test_no_color_beats_the_terminal
  _hi_check "Empty means on (non-empty rule)" test_no_color_empty_means_on
  _hi_check "Blanks the palette at source time" test_no_color_blanks_the_palette_at_source_time

  _hi_h2 "Testing: _HI_COLOR_SCHEME (HI.50)"
  _hi_check "The colors file's [scheme] and [palette] are read" test_color_tables_read_the_colors_file
  _hi_check "_hi_has_truecolor reads COLORTERM" test_has_truecolor_reads_colorterm
  _hi_check "_HI_TRUECOLOR overrides both ways" test_truecolor_override_wins_both_ways
  _hi_check "A scheme escape keeps the 16-color prefix" test_scheme_escape_keeps_the_16_color_prefix
  _hi_check "Inert without truecolor" test_scheme_is_inert_without_truecolor
  _hi_check "Inert under NO_COLOR" test_scheme_is_inert_under_no_color
  _hi_check "An unknown scheme falls back to 16 colors" test_unknown_scheme_falls_back_to_16_color
  _hi_check "Every slot of a list is six hex digits" test_scheme_hex_is_six_hex_digits_for_every_slot
  _hi_check "The palette agrees with _hi_color_escape under a scheme" test_palette_vars_agree_with_color_escape_under_a_scheme
  _hi_check "The hash ignores the scheme" test_hash_color_ignores_the_scheme
  _hi_check "_hi_scheme_words counts a 24/48-word list" test_scheme_words_counts_a_list
  _hi_check "The extras render by fallback pair and hex" test_extra_names_render_by_fallback_and_hex
  _hi_check "_hi_color_base names the 16-color half" test_color_base_names_the_16_color_half
  _hi_check "Every extra has its own hex in every table" test_extra_names_have_a_hex_in_every_table
  _hi_check "fish gets the base name beside the hex" test_prompt_colors_hand_fish_the_base_name
  _hi_check "A 24-word list renders" test_scheme_list_of_twenty_four_renders
  _hi_check "Slots 24-47 fold to the first bank without 48 words" test_scheme_second_bank_folds_without_48_words
  _hi_check "A malformed list falls back to 16 colors" test_scheme_bad_list_falls_back_to_16_color
  _hi_check "_hi_scheme_ok takes only lists" test_scheme_ok_takes_names_and_lists
  _hi_check "_hi_scheme_label names every shape" test_scheme_label_names_every_shape
  _hi_check "_hi_ramp_ok takes eight color names" test_ramp_ok_takes_eight_color_names
  _hi_check "_hi_dir_member_ok takes plain names only" test_dir_member_ok_takes_plain_names_only
  _hi_check "_hi_flag_word: joined, next, or nothing" test_flag_word_takes_joined_next_or_nothing
  _hi_check "_hi_ramp_label names every shape" test_ramp_label_names_every_shape

  _hi_h2 "Testing: _hi_cecho"
  _hi_check "Prints the text verbatim" test_cecho_prints_the_text_verbatim
  _hi_check "...and still expands the palette" test_cecho_still_expands_the_palette

  _hi_h2 "Testing: _hi_hash_color"
  _hi_check_eq "Deterministic across calls" "$(_hi_hash_color someuser)" _hi_hash_color someuser
  _hi_check "Matches hand-computed buckets" test_hash_color_matches_hand_computed_bucket

  _hi_h2 "Testing: _hi_override_color"
  _hi_check "Exact match" test_override_color_exact_match
  _hi_check "No match fails" test_override_color_no_match_fails
  _hi_check "LOCALUSER special case" test_override_color_localuser_special_case
  _hi_check "LOCALHOSTNAME special case" test_override_color_localhostname_special_case

  _hi_h2 "Testing: config/colors' rows, and a pin's own hex"
  _hi_check "_hi_toml_row reads a key and its string or array" test_toml_row_reads_the_subset
  _hi_check_requires zsh "...in zsh too" test_zsh_toml_row_agrees_with_bash
  _hi_check "The hex joins the name, from every reader" test_pin_hex_joins_the_name
  _hi_check "A leading # is allowed, either case" test_pin_hex_accepts_a_leading_hash_and_either_case
  _hi_check "The hex paints the escape, over any scheme" test_pin_hex_paints_the_escape_over_the_scheme
  _hi_check "zsh and fish get the hex and the base name" test_pin_hex_reaches_the_hex_and_base_readers
  _hi_check "A malformed hex field is ignored" test_pin_hex_ignores_a_malformed_hex_field
  _hi_check "Text after the hex is ignored" test_pin_hex_ignores_trailing_text
  _hi_check "Rows are scoped to their [type] table" test_colors_rows_are_scoped_to_their_section
  _hi_check "Comments, blanks and the old rows are skipped" test_colors_skips_comments_blanks_and_old_rows
  _hi_check "A pattern row is a glob, not an exact pin" test_colors_pattern_row_is_a_glob
  _hi_check "A batch reads the file once, a lone scan every time" test_colors_scan_reads_a_batch_once
  _hi_check_requires zsh "A pinned hex agrees in zsh" test_zsh_pin_hex_agrees_with_bash

  _hi_h2 "Testing: _hi_elapsed / _hi_sum / _hi_du_size"
  _hi_check "Elapsed gives awk's answer, and falls back to it" test_elapsed_matches_awk
  _hi_check "A sum gives awk's answer, and falls back to it" test_sum_matches_awk
  _hi_check "du's size drops a flag du refuses" test_du_size_drops_a_flag_du_refuses
  _hi_check "...and keeps one du takes, asked once" test_du_size_keeps_a_flag_du_takes

  _hi_h2 "Testing: _hi_signal"
  _hi_check "A target or an owner of 1 or below is refused" test_signal_refuses_one_and_below
  _hi_check "An ended process is refused" test_signal_skips_an_ended_process
  _hi_check "A live one only for its owner or its command line" test_signal_reaches_only_its_own

  _hi_suite_end "core.sh"
}

# a part (core_*_test.sh) sources this file for what is above and runs its own
[ -n "${_HI_CORE_PART:-}" ] || run_core_tests
